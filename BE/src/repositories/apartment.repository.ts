import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

const summarySelect = {
    apartment_id: true,
    apartment_number: true,
    floor_number: true,
    area: true,
} as const;

const detailSelect = {
    ...summarySelect,
    bedroom_count: true,
    sale_status: true,
    handover_status: true,
} as const;

const statusHistorySelect = {
    history_id: true,
    change_type: true,
    previous_status: true,
    new_status: true,
    changed_at: true,
} as const;

export type HomeownerScope = {
    kind: "homeowner";
    accountId: bigint;
    now: Date;
};

export type ApartmentStatusHistoryRow =
    Prisma.apartment_status_historyGetPayload<{
        select: typeof statusHistorySelect;
    }>;

type StatusChanged = {
    apartmentId: bigint;
    actorId: bigint;
    changeType: "SALE_STATUS" | "HANDOVER_STATUS";
    expected: string;
    next: string;
};

function activeOwnershipWhere(
    scope: HomeownerScope,
): Prisma.ownership_assignmentWhereInput {
    return {
        homeowner_account_id: scope.accountId,
        effective_from: { lte: scope.now },
        OR: [{ effective_until: null }, { effective_until: { gt: scope.now } }],
    };
}

export async function findApartmentsForHomeowner(scope: HomeownerScope) {
    const assignments = await prisma.ownership_assignment.findMany({
        where: activeOwnershipWhere(scope),
        select: {
            apartment: { select: summarySelect },
        },
        orderBy: {
            apartment: { apartment_number: "asc" },
        },
    });

    return assignments.map((assignment) => assignment.apartment);
}

export async function findApartmentByIdForHomeowner(
    apartmentId: bigint,
    scope: HomeownerScope,
) {
    const assignment = await prisma.ownership_assignment.findFirst({
        where: {
            ...activeOwnershipWhere(scope),
            apartment_id: apartmentId,
        },

        select: {
            apartment: { select: detailSelect },
        },
    });

    return assignment?.apartment ?? null;
}

export function findApartmentsForAdmin() {
    return prisma.apartment.findMany({
        select: summarySelect,
        orderBy: { apartment_number: "asc" },
    });
}

export function findApartmentByIdForAdmin(apartmentId: bigint) {
    return prisma.apartment.findUnique({
        where: { apartment_id: apartmentId },
        select: detailSelect,
    });
}

export function changeApartmentStatus(input: StatusChanged) {
    return prisma.$transaction(
        async (tx) => {
            const [row] = await tx.$queryRaw<
                {
                    sale_status: string;
                    handover_status: string;
                }[]
            >`
                SELECT sale_status, handover_status
                FROM blue_moon.apartment
                WHERE apartment_id = ${input.apartmentId}
                FOR NO KEY UPDATE
            `;

            if (!row) return { kind: "not-found" } as const;

            const current =
                input.changeType === "SALE_STATUS"
                    ? row.sale_status
                    : row.handover_status;

            if (current !== input.expected)
                return { kind: "status-changed" } as const;

            if (current === input.next) return { kind: "same-status" } as const;

            const change = await tx.apartment_status_history.create({
                data: {
                    apartment_id: input.apartmentId,
                    recorded_by_account_id: input.actorId,
                    change_type: input.changeType,
                    previous_status: current,
                    new_status: input.next,
                },

                select: statusHistorySelect,
            });

            const apartment = await tx.apartment.findUniqueOrThrow({
                where: { apartment_id: input.apartmentId },
                select: { sale_status: true, handover_status: true },
            });

            return { kind: "ok", apartment, change } as const;
        },
        { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted },
    );
}

export function findApartmentStatusHistory(
    apartmentId: bigint,
    homeownerAccountId: bigint | null,
) {
    return prisma.$queryRaw<
        (ApartmentStatusHistoryRow | { history_id: null })[]
    >`
        SELECT h.history_id, h.change_type, h.previous_status, h.new_status, h.changed_at
        FROM blue_moon.apartment a
        LEFT JOIN blue_moon.apartment_status_history h ON h.apartment_id = a.apartment_id
        WHERE a.apartment_id = ${apartmentId}
          AND (
            ${homeownerAccountId}::bigint IS NULL
            OR EXISTS (
                SELECT 1
                FROM blue_moon.current_apartment_ownership o
                WHERE o.apartment_id = a.apartment_id
                  AND o.homeowner_account_id = ${homeownerAccountId}::bigint
            )
          )
        ORDER BY h.history_id DESC
    `;
}
