import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { ownedApartmentIds } from "./ownership.repository.ts";

type Tx = Prisma.TransactionClient;
export type AnnouncementScope = { kind: "admin" } | { kind: "homeowner"; accountId: bigint };

function announcementSelect(readerId: bigint | null) {
    return {
        announcement_id: true,
        title: true,
        content: true,
        status: true,
        audience: true,
        created_at: true,
        published_at: true,
        expires_at: true,
        user_account: { select: { account_id: true, display_name: true } },
        announcement_apartment: {
            select: { apartment_id: true, apartment: { select: { apartment_number: true } } },
            orderBy: { apartment_id: "asc" },
        },
        announcement_read: {
            where: { account_id: readerId ?? -1n },
            select: { read_at: true },
        },
    } as const satisfies Prisma.announcementSelect;
}

export type AnnouncementRow = Prisma.announcementGetPayload<{ select: ReturnType<typeof announcementSelect> }>;

/**
 * What a homeowner may see: published, not expired, and either for the whole
 * building or for an apartment they own now.
 */
async function homeownerWhere(tx: Tx, accountId: bigint, now: Date): Promise<Prisma.announcementWhereInput> {
    const owned = await ownedApartmentIds(tx, accountId, now);
    return {
        status: "PUBLISHED",
        OR: [{ expires_at: null }, { expires_at: { gt: now } }],
        AND: [{
            OR: [
                { audience: "ALL" },
                { audience: "APARTMENTS", announcement_apartment: { some: { apartment_id: { in: owned } } } },
            ],
        }],
    };
}

async function scopeWhere(tx: Tx, scope: AnnouncementScope) {
    return scope.kind === "homeowner" ? homeownerWhere(tx, scope.accountId, new Date()) : {};
}

const readerOf = (scope: AnnouncementScope) => (scope.kind === "homeowner" ? scope.accountId : null);

export function listAnnouncements(scope: AnnouncementScope, status: string | null) {
    return prisma.$transaction(async (tx) => tx.announcement.findMany({
        where: { ...(await scopeWhere(tx, scope)), ...(status ? { status } : {}) },
        orderBy: [{ published_at: { sort: "desc", nulls: "first" } }, { announcement_id: "desc" }],
        select: announcementSelect(readerOf(scope)),
    }));
}

export function findAnnouncement(scope: AnnouncementScope, id: bigint) {
    return prisma.$transaction(async (tx) => tx.announcement.findFirst({
        where: { announcement_id: id, ...(await scopeWhere(tx, scope)) },
        select: announcementSelect(readerOf(scope)),
    }));
}

export type AnnouncementContent = {
    title: string;
    content: string;
    audience: "ALL" | "APARTMENTS";
    apartmentIds: bigint[];
    expiresAt: Date | null;
};

async function missingApartments(tx: Tx, ids: bigint[]) {
    const found = await tx.apartment.findMany({ where: { apartment_id: { in: ids } }, select: { apartment_id: true } });
    return ids.filter((id) => !found.some((a) => a.apartment_id === id));
}

export function createAnnouncement(input: AnnouncementContent & { publish: boolean; actor: bigint }) {
    return prisma.$transaction(async (tx) => {
        const missing = await missingApartments(tx, input.apartmentIds);
        if (missing.length > 0) return { kind: "apartments-not-found", missing } as const;

        const now = new Date();
        const created = await tx.announcement.create({
            data: {
                title: input.title,
                content: input.content,
                audience: input.audience,
                expires_at: input.expiresAt,
                created_at: now,
                status: input.publish ? "PUBLISHED" : "DRAFT",
                published_at: input.publish ? now : null,
                published_by_account_id: input.publish ? input.actor : null,
                announcement_apartment: { create: input.apartmentIds.map((apartment_id) => ({ apartment_id })) },
            },
            select: announcementSelect(null),
        });
        return { kind: "created", announcement: created } as const;
    });
}

async function lockAnnouncement(tx: Tx, id: bigint) {
    const rows = await tx.$queryRaw<{ status: string; expires_at: Date | null }[]>`
        SELECT status, expires_at FROM blue_moon.announcement WHERE announcement_id = ${id} FOR UPDATE
    `;
    return rows[0] ?? null;
}

export function updateDraft(id: bigint, input: Partial<AnnouncementContent>) {
    return prisma.$transaction(async (tx) => {
        const locked = await lockAnnouncement(tx, id);
        if (!locked) return { kind: "announcement-not-found" } as const;
        if (locked.status !== "DRAFT") return { kind: "not-draft", status: locked.status } as const;

        if (input.apartmentIds) {
            const missing = await missingApartments(tx, input.apartmentIds);
            if (missing.length > 0) return { kind: "apartments-not-found", missing } as const;
            await tx.announcement_apartment.deleteMany({ where: { announcement_id: id } });
            await tx.announcement_apartment.createMany({
                data: input.apartmentIds.map((apartment_id) => ({ announcement_id: id, apartment_id })),
            });
        }
        const updated = await tx.announcement.update({
            where: { announcement_id: id },
            data: {
                ...(input.title !== undefined ? { title: input.title } : {}),
                ...(input.content !== undefined ? { content: input.content } : {}),
                ...(input.audience !== undefined ? { audience: input.audience } : {}),
                ...(input.expiresAt !== undefined ? { expires_at: input.expiresAt } : {}),
            },
            select: announcementSelect(null),
        });
        return { kind: "ok", announcement: updated } as const;
    });
}

export function publishAnnouncement(id: bigint, actor: bigint) {
    return prisma.$transaction(async (tx) => {
        const locked = await lockAnnouncement(tx, id);
        if (!locked) return { kind: "announcement-not-found" } as const;
        if (locked.status === "DRAFT") {
            const now = new Date();
            if (locked.expires_at && locked.expires_at <= now) return { kind: "already-expired" } as const;
            await tx.announcement.update({
                where: { announcement_id: id },
                data: { status: "PUBLISHED", published_at: now, published_by_account_id: actor },
            });
        } else if (locked.status !== "PUBLISHED") {
            return { kind: "not-draft", status: locked.status } as const;
        }
        const row = await tx.announcement.findUniqueOrThrow({ where: { announcement_id: id }, select: announcementSelect(null) });
        return { kind: "ok", announcement: row } as const;
    });
}

export function archiveAnnouncement(id: bigint) {
    return prisma.$transaction(async (tx) => {
        const locked = await lockAnnouncement(tx, id);
        if (!locked) return { kind: "announcement-not-found" } as const;
        if (locked.status !== "ARCHIVED") {
            await tx.announcement.update({ where: { announcement_id: id }, data: { status: "ARCHIVED" } });
        }
        const row = await tx.announcement.findUniqueOrThrow({ where: { announcement_id: id }, select: announcementSelect(null) });
        return { kind: "ok", announcement: row } as const;
    });
}

/** Keeps the first time the homeowner opened it; reading again changes nothing. */
export function markRead(accountId: bigint, id: bigint) {
    return prisma.$transaction(async (tx) => {
        const scope = { kind: "homeowner", accountId } as const;
        const visible = await tx.announcement.findFirst({
            where: { announcement_id: id, ...(await scopeWhere(tx, scope)) },
            select: { announcement_id: true },
        });
        if (!visible) return { kind: "announcement-not-found" } as const;
        await tx.$executeRaw`
            INSERT INTO blue_moon.announcement_read (announcement_id, account_id)
            VALUES (${id}, ${accountId})
            ON CONFLICT DO NOTHING
        `;
        const row = await tx.announcement.findUniqueOrThrow({ where: { announcement_id: id }, select: announcementSelect(accountId) });
        return { kind: "ok", announcement: row } as const;
    });
}
