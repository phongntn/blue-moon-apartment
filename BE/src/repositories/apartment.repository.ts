import { prisma } from "../db.ts";
import type { Prisma } from "../generated/prisma/client.ts";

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

export type HomeownerScope = {
    kind: "homeowner";
    accountId: bigint;
    now: Date;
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
