import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

const accountSelect = {
    account_id: true,
    username: true,
    display_name: true,
    status: true,
    role: { select: { role_code: true } },
} as const;

export function createSession(accountId: bigint, refreshTokenHash: string, expiresAt: Date) {
    return prisma.$transaction(async (tx) => {
        // Hold the account row from the last ACTIVE check through session insertion.
        const [active] = await tx.$queryRaw<{ account_id: bigint }[]>`
            SELECT account_id FROM blue_moon.user_account
            WHERE account_id = ${accountId} AND status = 'ACTIVE'
            FOR SHARE
        `;
        if (!active) return null;

        return tx.auth_session.create({
            data: {
                account_id: accountId,
                refresh_token_hash: refreshTokenHash,
                expires_at: expiresAt,
            },
            select: { session_id: true },
        });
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

function findUsedToken(tx: Prisma.TransactionClient, tokenHash: string) {
    return tx.auth_session_used_refresh_token.findUnique({
        where: { token_hash: tokenHash },
        select: { session_id: true },
    });
}

function revokeSession(tx: Prisma.TransactionClient, sessionId: bigint, now: Date) {
    return tx.auth_session.updateMany({
        where: { session_id: sessionId, revoked_at: null },
        data: { revoked_at: now },
    });
}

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
            const used = await findUsedToken(tx, presentedHash);
            if (!used) return { kind: "not-found" } as const;
            await revokeSession(tx, used.session_id, now);
            return { kind: "reused" } as const;
        }

        if (session.revoked_at) return { kind: "revoked" } as const;

        if (session.expires_at <= now || session.user_account.status !== "ACTIVE") {
            await revokeSession(tx, session.session_id, now);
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
        if (rotated.count !== 1) {
            // A second refresh may already have rotated the hash we read.
            await revokeSession(tx, session.session_id, now);
            return { kind: "revoked" } as const;
        }
        await tx.auth_session_used_refresh_token.create({
            data: { token_hash: presentedHash, session_id: session.session_id },
        });

        return {
            kind: "rotated",
            sessionId: session.session_id,
            account: session.user_account,
            expiresAt,
        } as const;
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}

export function revokeSessionByToken(refreshTokenHash: string, now: Date) {
    return prisma.$transaction(async (tx) => {
        const session = await tx.auth_session.findUnique({
            where: { refresh_token_hash: refreshTokenHash },
            select: { session_id: true },
        }) ?? await findUsedToken(tx, refreshTokenHash);
        if (session) await revokeSession(tx, session.session_id, now);
    }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
}
