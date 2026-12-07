import { prisma } from "../db.ts";

const profileSelect = {
    account_id: true,
    username: true,
    display_name: true,
    role: { select: { role_code: true } },
} as const;

const managedAccountSelect = { ...profileSelect, status: true } as const;

export function findAccountForLogin(username: string) {
    return prisma.user_account.findUnique({
        where: { username },
        select: {
            ...profileSelect,
            password_hash: true,
            status: true,
        },
    });
}

type CreateHomeownerInput = {
    username: string;
    displayName: string;
    email: string;
    phoneNumber: string | null;
    passwordHash: string;
};

export function createHomeownerAccount(input: CreateHomeownerInput) {
    return prisma.user_account.create({
        data: {
            username: input.username,
            display_name: input.displayName,
            email: input.email,
            phone_number: input.phoneNumber,
            password_hash: input.passwordHash,
            role: { connect: { role_code: "HOMEOWNER" } },
            status: "ACTIVE",
        },
        select: managedAccountSelect,
    });
}

export function lockHomeownerAccount(accountId: bigint) {
    return prisma.$transaction(async (tx) => {
        const homeowner = {
            account_id: accountId,
            role: { role_code: "HOMEOWNER" },
        };

        // Update only ACTIVE accounts. Never change INACTIVE to LOCKED.
        await tx.user_account.updateMany({
            where: { ...homeowner, status: "ACTIVE" },
            data: { status: "LOCKED" },
        });

        // Sign the account out everywhere. Also covers a repeated lock request.
        await tx.auth_session.updateMany({
            where: { account_id: accountId, revoked_at: null, user_account: homeowner },
            data: { revoked_at: new Date() },
        });

        return tx.user_account.findFirst({
            where: homeowner,
            select: managedAccountSelect,
        });
    });
}
