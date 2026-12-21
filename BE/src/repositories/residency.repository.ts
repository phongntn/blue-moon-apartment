import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { businessDate } from "../utils/inputs.ts";
import { findCurrentOwnershipForApartment } from "./ownership.repository.ts";

const residentSelect = {
    resident_id: true,
    full_name: true,
    phone_number: true,
} as const;

const residencySelect = {
    residency_id: true,
    apartment_id: true,
    move_in_date: true,
    move_out_date: true,
    residency_type: true,
    resident: { select: residentSelect },
} as const;

export type ResidentRow = Prisma.residentGetPayload<{ select: typeof residentSelect }>;
export type ResidencyRow = Prisma.residencyGetPayload<{ select: typeof residencySelect }>;

type ApartmentScope = { kind: "admin" } | { kind: "homeowner"; accountId: bigint };
type ResidentEdits = { full_name?: string; phone_number?: string | null };

function activeResidencyWhere(today: Date): Prisma.residencyWhereInput {
    return {
        move_in_date: { lte: today },
        OR: [{ move_out_date: null }, { move_out_date: { gt: today } }],
    };
}

async function lockApartment(tx: Prisma.TransactionClient, apartmentId: bigint) {
    const rows = await tx.$queryRaw<{ apartment_id: bigint }[]>`
        SELECT apartment_id FROM blue_moon.apartment
        WHERE apartment_id = ${apartmentId} FOR UPDATE
    `;
    return rows.length > 0;
}

async function lockResident(tx: Prisma.TransactionClient, residentId: bigint) {
    const rows = await tx.$queryRaw<{ resident_id: bigint }[]>`
        SELECT resident_id FROM blue_moon.resident
        WHERE resident_id = ${residentId} FOR UPDATE
    `;
    return rows.length > 0;
}

async function hasApartmentScope(
    tx: Prisma.TransactionClient,
    apartmentId: bigint,
    scope: ApartmentScope,
) {
    if (scope.kind === "admin") return true;
    const owner = await findCurrentOwnershipForApartment(apartmentId, new Date(), tx);
    return owner?.homeowner_account_id === scope.accountId;
}

export function listResidencies(apartmentId: bigint, scope: ApartmentScope, currentOnly: boolean, today: Date) {
    return prisma.$transaction(async (tx) => {
        const apartment = await tx.apartment.findUnique({
            where: { apartment_id: apartmentId },
            select: { apartment_id: true },
        });
        if (!apartment || !(await hasApartmentScope(tx, apartmentId, scope))) {
            return { kind: "apartment-not-found" } as const;
        }

        const rows = await tx.residency.findMany({
            where: {
                apartment_id: apartmentId,
                ...(currentOnly ? activeResidencyWhere(today) : {}),
            },
            select: residencySelect,
            orderBy: [{ move_in_date: "desc" }, { residency_id: "desc" }],
        });
        return { kind: "ok", rows } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}

export async function listAvailableResidents(apartmentId: bigint, today: Date, name: string) {
    const apartment = await prisma.apartment.findUnique({
        where: { apartment_id: apartmentId },
        select: { apartment_id: true },
    });
    if (!apartment) return { kind: "apartment-not-found" } as const;

    const rows = await prisma.$queryRaw<ResidentRow[]>`
        SELECT r.resident_id, r.full_name, r.phone_number
        FROM blue_moon.resident r
        WHERE strpos(lower(r.full_name), lower(${name})) > 0
          AND NOT EXISTS (
              SELECT 1 FROM blue_moon.residency s
              WHERE s.resident_id = r.resident_id
                AND s.move_in_date <= ${today}::date
                AND (s.move_out_date IS NULL OR s.move_out_date > ${today}::date)
          )
        ORDER BY r.full_name, r.resident_id
    `;
    return { kind: "ok", rows } as const;
}

type MoveInInput = {
    apartmentId: bigint;
    moveInDate: Date;
    residencyType: string;
    resident: { kind: "existing"; id: bigint } | {
        kind: "new";
        fullName: string;
        phoneNumber?: string;
    };
};

function isResidencyPeriodConstraint(error: unknown) {
    return error instanceof Prisma.PrismaClientKnownRequestError &&
        /["`](?:ex_residency_resident_period|uq_residency_open)["`]/.test(error.message);
}

export async function createResidency(input: MoveInInput) {
    try {
        return await prisma.$transaction(async (tx) => {
            if (!(await lockApartment(tx, input.apartmentId))) {
                return { kind: "apartment-not-found" } as const;
            }

            let residentId: bigint;
            if (input.resident.kind === "existing") {
                residentId = input.resident.id;
                if (!(await lockResident(tx, residentId))) {
                    return { kind: "resident-not-found" } as const;
                }

                // The new period has no end, so any period ending after its start conflicts.
                const overlap = await tx.residency.findFirst({
                    where: {
                        resident_id: residentId,
                        OR: [{ move_out_date: null }, { move_out_date: { gt: input.moveInDate } }],
                    },
                    select: { residency_id: true },
                });
                if (overlap) return { kind: "residency-period-conflict" } as const;
            } else {
                const resident = await tx.resident.create({
                    data: { full_name: input.resident.fullName, phone_number: input.resident.phoneNumber },
                    select: { resident_id: true },
                });
                residentId = resident.resident_id;
            }

            const row = await tx.residency.create({
                data: {
                    apartment_id: input.apartmentId,
                    resident_id: residentId,
                    move_in_date: input.moveInDate,
                    residency_type: input.residencyType,
                },
                select: residencySelect,
            });
            return { kind: "created", row } as const;
        }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
    } catch (error) {
        if (isResidencyPeriodConstraint(error)) {
            return { kind: "residency-period-conflict" } as const;
        }
        throw error;
    }
}

export function updateResident(
    apartmentId: bigint,
    residentId: bigint,
    scope: ApartmentScope,
    edits: ResidentEdits,
    residencyType?: string,
) {
    return prisma.$transaction(async (tx) => {
        // Ownership transfers take the same apartment lock.
        if (!(await lockApartment(tx, apartmentId)) || !(await hasApartmentScope(tx, apartmentId, scope))) {
            return { kind: "apartment-not-found" } as const;
        }
        if (!(await lockResident(tx, residentId))) return { kind: "resident-not-found" } as const;

        const residency = await tx.residency.findFirst({
            where: {
                apartment_id: apartmentId,
                resident_id: residentId,
                ...activeResidencyWhere(businessDate()),
            },
            select: { residency_id: true, resident: { select: residentSelect } },
        });
        if (!residency) return { kind: "resident-not-found" } as const;

        if (residencyType !== undefined) {
            await tx.residency.update({
                where: { residency_id: residency.residency_id },
                data: { residency_type: residencyType },
            });
        }

        if (Object.keys(edits).length === 0) {
            return { kind: "ok", row: residency.resident } as const;
        }
        const row = await tx.resident.update({
            where: { resident_id: residentId },
            data: edits,
            select: residentSelect,
        });
        return { kind: "ok", row } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}

export async function endResidency(apartmentId: bigint, residencyId: bigint, moveOutDate: Date) {
    try {
        return await prisma.$transaction(async (tx) => {
            if (!(await lockApartment(tx, apartmentId))) {
                return { kind: "apartment-not-found" } as const;
            }
            const residency = await tx.residency.findFirst({
                where: { apartment_id: apartmentId, residency_id: residencyId },
                select: { resident_id: true, move_in_date: true, move_out_date: true },
            });
            if (!residency) return { kind: "residency-not-found" } as const;
            if (residency.move_out_date !== null) return { kind: "residency-already-ended" } as const;
            if (moveOutDate <= residency.move_in_date) return { kind: "invalid-input" } as const;

            await lockResident(tx, residency.resident_id);
            const row = await tx.residency.update({
                where: { residency_id: residencyId },
                data: { move_out_date: moveOutDate },
                select: residencySelect,
            });
            return { kind: "ok", row } as const;
        }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
    } catch (error) {
        if (isResidencyPeriodConstraint(error)) {
            return { kind: "residency-period-conflict" } as const;
        }
        throw error;
    }
}
