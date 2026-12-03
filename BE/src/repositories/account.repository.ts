import { prisma } from "../db.ts";

const profileSelect = {
    account_id: true,
    username: true,
    display_name: true,
    role: { select: { role_code: true } },
} as const;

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

export function findActiveAccountById(accountId: bigint) {
    return prisma.user_account.findUnique({
        where: { account_id: accountId, status: "ACTIVE" },
        select: profileSelect,
    });
}
