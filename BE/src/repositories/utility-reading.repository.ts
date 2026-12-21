import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { findCurrentOwnershipForApartment } from "./ownership.repository.ts";

const readingSelect = {
    reading_id: true,
    apartment_id: true,
    utility_type: true,
    billing_period: true,
    previous_reading: true,
    current_reading: true,
    consumption: true,
    recorded_at: true,
    note: true,
    user_account: { select: { account_id: true, display_name: true } },
    invoice_item: { select: { invoice: { select: { document_status: true } } } },
} as const;

export type ReadingRow = Prisma.utility_readingGetPayload<{ select: typeof readingSelect }>;
type ApartmentScope = { kind: "admin" } | { kind: "homeowner"; accountId: bigint };
type Tx = Prisma.TransactionClient;

/** A reading is locked once an issued invoice bills it. */
export function isLocked(row: Pick<ReadingRow, "invoice_item">) {
    return row.invoice_item.some((item) => item.invoice.document_status === "ISSUED");
}

async function lockApartment(tx: Tx, apartmentId: bigint) {
    const rows = await tx.$queryRaw<{ apartment_id: bigint }[]>`
        SELECT apartment_id FROM blue_moon.apartment
        WHERE apartment_id = ${apartmentId} FOR UPDATE
    `;
    return rows.length > 0;
}

function earlierReading(tx: Tx, apartmentId: bigint, utilityType: string, period: Date) {
    return tx.utility_reading.findFirst({
        where: { apartment_id: apartmentId, utility_type: utilityType, billing_period: { lt: period } },
        orderBy: { billing_period: "desc" },
        select: readingSelect,
    });
}

function laterReading(tx: Tx, apartmentId: bigint, utilityType: string, period: Date) {
    return tx.utility_reading.findFirst({
        where: { apartment_id: apartmentId, utility_type: utilityType, billing_period: { gt: period } },
        orderBy: { billing_period: "asc" },
        select: readingSelect,
    });
}

type ListFilters = { utilityType: string | null; from: Date | null; to: Date | null };

export function listReadings(apartmentId: bigint | null, scope: ApartmentScope, filters: ListFilters) {
    return prisma.$transaction(async (tx) => {
        if (apartmentId !== null) {
            const apartment = await tx.apartment.findUnique({
                where: { apartment_id: apartmentId },
                select: { apartment_id: true },
            });
            if (!apartment) return { kind: "apartment-not-found" } as const;
            if (scope.kind === "homeowner") {
                const owner = await findCurrentOwnershipForApartment(apartmentId, new Date(), tx);
                if (owner?.homeowner_account_id !== scope.accountId) return { kind: "apartment-not-found" } as const;
            }
        } else if (scope.kind !== "admin") {
            return { kind: "forbidden" } as const;
        }

        const rows = await tx.utility_reading.findMany({
            where: {
                ...(apartmentId !== null ? { apartment_id: apartmentId } : {}),
                ...(filters.utilityType ? { utility_type: filters.utilityType } : {}),
                billing_period: {
                    ...(filters.from ? { gte: filters.from } : {}),
                    ...(filters.to ? { lte: filters.to } : {}),
                },
            },
            orderBy: [{ billing_period: "desc" }, { apartment_id: "asc" }, { utility_type: "asc" }],
            select: readingSelect,
        });
        return { kind: "ok", rows } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

type CreateInput = {
    apartmentId: bigint;
    utilityType: string;
    period: Date;
    currentReading: Prisma.Decimal;
    previousReading: Prisma.Decimal | null;
    note: string | null;
    recordedBy: bigint;
};

export function createReading(input: CreateInput) {
    return prisma.$transaction(async (tx) => {
        // Readings of one apartment are written one at a time, so the
        // duplicate and previous-reading checks below cannot race.
        if (!(await lockApartment(tx, input.apartmentId))) return { kind: "apartment-not-found" } as const;

        const existing = await tx.utility_reading.findUnique({
            where: {
                apartment_id_utility_type_billing_period: {
                    apartment_id: input.apartmentId,
                    utility_type: input.utilityType,
                    billing_period: input.period,
                },
            },
            select: readingSelect,
        });
        if (existing) return { kind: "exists", row: existing } as const;

        if (await laterReading(tx, input.apartmentId, input.utilityType, input.period)) {
            return { kind: "later-reading-exists" } as const;
        }

        const earlier = await earlierReading(tx, input.apartmentId, input.utilityType, input.period);
        const previous = input.previousReading ?? earlier?.current_reading ?? null;
        if (previous === null) return { kind: "previous-required" } as const;
        if (earlier && !previous.equals(earlier.current_reading) && !input.note) {
            return { kind: "note-required", expectedPrevious: earlier.current_reading } as const;
        }
        if (input.currentReading.lessThan(previous)) return { kind: "below-previous", previous } as const;

        const row = await tx.utility_reading.create({
            data: {
                apartment_id: input.apartmentId,
                utility_type: input.utilityType,
                billing_period: input.period,
                previous_reading: previous,
                current_reading: input.currentReading,
                note: input.note,
                recorded_by_account_id: input.recordedBy,
            },
            select: readingSelect,
        });
        return { kind: "created", row } as const;
    });
}

type UpdateInput = {
    apartmentId: bigint;
    readingId: bigint;
    currentReading?: Prisma.Decimal;
    previousReading?: Prisma.Decimal;
    note?: string | null;
    recordedBy: bigint;
};

export function updateReading(input: UpdateInput) {
    return prisma.$transaction(async (tx) => {
        if (!(await lockApartment(tx, input.apartmentId))) return { kind: "apartment-not-found" } as const;

        const row = await tx.utility_reading.findFirst({
            where: { reading_id: input.readingId, apartment_id: input.apartmentId },
            select: readingSelect,
        });
        if (!row) return { kind: "reading-not-found" } as const;
        if (isLocked(row)) return { kind: "reading-locked" } as const;

        const previous = input.previousReading ?? row.previous_reading;
        const current = input.currentReading ?? row.current_reading;
        const note = input.note === undefined ? row.note : input.note;

        const earlier = await earlierReading(tx, row.apartment_id, row.utility_type, row.billing_period);
        if (earlier && !previous.equals(earlier.current_reading) && !note) {
            return { kind: "note-required", expectedPrevious: earlier.current_reading } as const;
        }
        if (current.lessThan(previous)) return { kind: "below-previous", previous } as const;

        // The next period normally starts from this period's current reading.
        // Keep that chain intact when the current reading changes.
        const next = await laterReading(tx, row.apartment_id, row.utility_type, row.billing_period);
        const chained = next !== null && next.previous_reading.equals(row.current_reading);
        if (chained && !current.equals(row.current_reading)) {
            if (isLocked(next)) return { kind: "next-reading-locked" } as const;
            if (next.current_reading.lessThan(current)) return { kind: "above-next-reading", nextCurrent: next.current_reading } as const;
            await tx.utility_reading.update({
                where: { reading_id: next.reading_id },
                data: { previous_reading: current },
            });
        }

        const updated = await tx.utility_reading.update({
            where: { reading_id: row.reading_id },
            data: {
                previous_reading: previous,
                current_reading: current,
                note,
                recorded_by_account_id: input.recordedBy,
                recorded_at: new Date(),
            },
            select: readingSelect,
        });
        return { kind: "ok", row: updated } as const;
    });
}
