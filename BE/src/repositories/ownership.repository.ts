import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

export async function lockApartmentsForOwnership(tx: Prisma.TransactionClient, apartmentIds: bigint[]) {
    if (apartmentIds.length === 0) return;
    // Transfer takes FOR UPDATE on the same rows before changing ownership.
    await tx.$queryRaw`
        SELECT apartment_id FROM blue_moon.apartment
        WHERE apartment_id IN (${Prisma.join(apartmentIds)})
        ORDER BY apartment_id FOR SHARE
    `;
}

export async function ownedApartmentIds(db: Prisma.TransactionClient, accountId: bigint, now = new Date()) {
    const rows = await db.ownership_assignment.findMany({
        where: {
            homeowner_account_id: accountId,
            effective_from: { lte: now },
            OR: [{ effective_until: null }, { effective_until: { gt: now } }],
        },
        select: { apartment_id: true },
    });
    return rows.map((row) => row.apartment_id);
}

type InitialOwnershipInput = {
    apartmentId: bigint;
    homeownerAccountId: bigint;
    createdByAccountId: bigint;
    reason: string;
};

export function createInitialOwnership(input: InitialOwnershipInput) {
    return prisma.$transaction(
        async (tx) => {
            // Serialize initial assignments for this apartment before checking its history.
            const apartments = await tx.$queryRaw<{ apartment_id: bigint }[]>`
                SELECT apartment_id
                FROM blue_moon.apartment
                WHERE apartment_id = ${input.apartmentId}
                FOR UPDATE
            `;

            if (apartments.length === 0) {
                return { kind: "apartment-not-found" } as const;
            }

            const existing = await tx.ownership_assignment.findFirst({
                where: { apartment_id: input.apartmentId },
                select: { assignment_id: true },
            });

            if (existing) {
                return { kind: "already-assigned" } as const;
            }

            const homeowner = await tx.user_account.findFirst({
                where: {
                    account_id: input.homeownerAccountId,
                    status: "ACTIVE",
                    role: { role_code: "HOMEOWNER" },
                },
                select: { account_id: true },
            });

            if (!homeowner) {
                return { kind: "invalid-homeowner" } as const;
            }

            const assignment = await tx.ownership_assignment.create({
                data: {
                    apartment_id: input.apartmentId,
                    homeowner_account_id: homeowner.account_id,
                    created_by_account_id: input.createdByAccountId,
                    effective_from: new Date(),
                    effective_until: null,
                    assignment_reason: input.reason,
                },
            });

            return { kind: "created", assignment } as const;
        },
        {
            isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted,
        },
    );
}

export function findCurrentOwnershipForApartment(
    apartmentId: bigint,
    at: Date,
    db: Prisma.TransactionClient = prisma,
) {
    return db.ownership_assignment.findFirst({
        where: {
            apartment_id: apartmentId,
            effective_from: { lte: at },
            OR: [{ effective_until: null }, { effective_until: { gt: at } }],
        },
        select: {
            assignment_id: true,
            homeowner_account_id: true,
            effective_from: true,
            user_account_ownership_assignment_homeowner_account_idTouser_account: {
                select: {
                    display_name: true,
                    username: true,
                    email: true,
                    phone_number: true,
                    status: true,
                },
            },
        },
    });
}

type TransferOwnershipInput = InitialOwnershipInput & {
    expectedAssignmentId: bigint;
};

export function transferOwnership(input: TransferOwnershipInput) {
    return prisma.$transaction(
        async (tx) => {
            const apartments = await tx.$queryRaw<{ apartment_id: bigint }[]>`
                SELECT apartment_id
                FROM blue_moon.apartment
                WHERE apartment_id = ${input.apartmentId}
                FOR UPDATE
            `;

            if (apartments.length === 0) {
                return { kind: "apartment-not-found" } as const;
            }

            const effectiveAt = new Date();
            const current = await findCurrentOwnershipForApartment(
                input.apartmentId,
                effectiveAt,
                tx,
            );

            if (
                !current ||
                current.assignment_id !== input.expectedAssignmentId
            ) {
                return { kind: "ownership-changed" } as const;
            }

            if (current.homeowner_account_id === input.homeownerAccountId) {
                return { kind: "same-homeowner" } as const;
            }

            const homeowner = await tx.user_account.findFirst({
                where: {
                    account_id: input.homeownerAccountId,
                    status: "ACTIVE",
                    role: { role_code: "HOMEOWNER" },
                },
                select: { account_id: true },
            });

            if (!homeowner) {
                return { kind: "invalid-homeowner" } as const;
            }

            const futureAssignment = await tx.ownership_assignment.findFirst({
                where: {
                    apartment_id: input.apartmentId,
                    effective_from: { gt: effectiveAt },
                },
                select: { assignment_id: true },
            });

            if (
                current.effective_from.getTime() >= effectiveAt.getTime() ||
                futureAssignment
            ) {
                return { kind: "ownership-period-conflict" } as const;
            }

            await tx.ownership_assignment.update({
                where: { assignment_id: current.assignment_id },
                data: {
                    effective_until: effectiveAt,
                    ending_reason: input.reason,
                },
            });

            const assignment = await tx.ownership_assignment.create({
                data: {
                    apartment_id: input.apartmentId,
                    homeowner_account_id: homeowner.account_id,
                    created_by_account_id: input.createdByAccountId,
                    effective_from: effectiveAt,
                    effective_until: null,
                    assignment_reason: input.reason,
                },
            });

            return {
                kind: "created",
                assignment,
                previousAssignmentId: current.assignment_id,
            } as const;
        },
        {
            isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted,
        },
    );
}
