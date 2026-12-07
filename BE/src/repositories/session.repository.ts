import { prisma } from "../db.ts";

const accountSelect = {
    account_id: true,
    username: true,
    display_name: true,
    status: true,
    role: { select: { role_code: true } },
} as const;

export function createSession(accountId: bigint, refreshTokenHash: string, expiresAt: Date) {
    return prisma.auth_session.create({
        data: {
            account_id: accountId,
            refresh_token_hash: refreshTokenHash,
            expires_at: expiresAt,
        },
        select: { session_id: true },
    });
}

export function findActiveSessionAccount(sessionId: bigint, accountId: bigint, now: Date) {
    return prisma.auth_session.findFirst({
        where: {
            session_id: sessionId,
            account_id: accountId,
            revoked_at: null,
            expires_at: { gt: now },
            user_account: { status: "ACTIVE" },
        },
        select: { user_account: { select: accountSelect } },
    });
}

type RotateInput = {
    presentedHash: string;
    nextHash: string;
    now: Date;
    idleLifetimeMs: number;
    absoluteLifetimeMs: number;
};

export function rotateSession(input: RotateInput) {
    const { presentedHash, nextHash, now } = input;

    return prisma.$transaction(async (tx) => {
        const session = await tx.auth_session.findUnique({
            where: { refresh_token_hash: presentedHash },
            select: {
                session_id: true,
                created_at: true,
                expires_at: true,
                revoked_at: true,
                user_account: { select: accountSelect },
            },
        });

        if (!session) {
            // A token that was already rotated away is being replayed: end that session.
            const reused = await tx.auth_session.updateMany({
                where: { previous_token_hash: presentedHash, revoked_at: null },
                data: { revoked_at: now },
            });
            return { kind: reused.count > 0 ? "reused" : "not-found" } as const;
        }

        if (session.revoked_at) return { kind: "revoked" } as const;

        if (session.expires_at <= now || session.user_account.status !== "ACTIVE") {
            await tx.auth_session.updateMany({
                where: { session_id: session.session_id, revoked_at: null },
                data: { revoked_at: now },
            });
            return { kind: "expired" } as const;
        }

        const absoluteEnd = session.created_at.getTime() + input.absoluteLifetimeMs;
        const expiresAt = new Date(Math.min(now.getTime() + input.idleLifetimeMs, absoluteEnd));

        // The hash condition makes concurrent refreshes with the same token rotate only once.
        const rotated = await tx.auth_session.updateMany({
            where: {
                session_id: session.session_id,
                refresh_token_hash: presentedHash,
                revoked_at: null,
            },
            data: {
                refresh_token_hash: nextHash,
                previous_token_hash: presentedHash,
                last_used_at: now,
                expires_at: expiresAt,
            },
        });
        if (rotated.count !== 1) return { kind: "revoked" } as const;

        return {
            kind: "rotated",
            sessionId: session.session_id,
            account: session.user_account,
            expiresAt,
        } as const;
    });
}

export function revokeSessionByToken(refreshTokenHash: string, now: Date) {
    return prisma.auth_session.updateMany({
        where: {
            OR: [
                { refresh_token_hash: refreshTokenHash },
                { previous_token_hash: refreshTokenHash },
            ],
            revoked_at: null,
        },
        data: { revoked_at: now },
    });
}
