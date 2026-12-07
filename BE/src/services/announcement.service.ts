import type { FieldError } from "../middleware/error-handler.ts";
import {
    archiveAnnouncement,
    createAnnouncement,
    findAnnouncement,
    listAnnouncements,
    markRead,
    publishAnnouncement,
    updateDraft,
} from "../repositories/announcement.repository.ts";
import type { AnnouncementContent, AnnouncementRow, AnnouncementScope } from "../repositories/announcement.repository.ts";
import { asObject, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

const statuses = ["DRAFT", "PUBLISHED", "ARCHIVED"];
const maxApartments = 500;

function scopeOf(user: UserProfile): AnnouncementScope | null {
    if (user.role === "ADMIN") return { kind: "admin" };
    if (user.role === "HOMEOWNER") return { kind: "homeowner", accountId: BigInt(user.id) };
    return null;
}

/** Homeowners do not see the target list, only that the notice is for them. */
function announcementData(row: AnnouncementRow, forAdmin: boolean) {
    return {
        id: row.announcement_id.toString(),
        title: row.title,
        content: row.content,
        status: row.status,
        audience: row.audience,
        apartments: forAdmin
            ? row.announcement_apartment.map((a) => ({ id: a.apartment_id.toString(), apartmentNumber: a.apartment.apartment_number }))
            : null,
        createdAt: row.created_at.toISOString(),
        publishedAt: row.published_at?.toISOString() ?? null,
        publishedBy: row.user_account ? { id: row.user_account.account_id.toString(), displayName: row.user_account.display_name } : null,
        expiresAt: row.expires_at?.toISOString() ?? null,
        readAt: forAdmin ? null : row.announcement_read[0]?.read_at.toISOString() ?? null,
    };
}

/** Title, content, audience, apartmentIds and expiresAt, shared by create and draft edit. */
function readContent(input: Record<string, unknown>, extraKeys: string[]) {
    const fields: FieldError[] = Object.keys(input)
        .filter((key) => !["title", "content", "audience", "apartmentIds", "expiresAt", ...extraKeys].includes(key))
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));

    const title = readText(input.title, 250);
    if (!title) fields.push({ field: "title", reason: input.title === undefined ? "REQUIRED" : "INVALID_LENGTH" });
    const content = readText(input.content, 10000);
    if (!content) fields.push({ field: "content", reason: input.content === undefined ? "REQUIRED" : "INVALID_LENGTH" });

    const audience = input.audience === "ALL" || input.audience === "APARTMENTS" ? input.audience : null;
    if (!audience) fields.push({ field: "audience", reason: input.audience === undefined ? "REQUIRED" : "INVALID_VALUE" });

    const apartmentIds: bigint[] = [];
    if (audience === "APARTMENTS") {
        if (!Array.isArray(input.apartmentIds) || input.apartmentIds.length === 0) {
            fields.push({ field: "apartmentIds", reason: input.apartmentIds === undefined ? "REQUIRED" : "INVALID_FORMAT" });
        } else if (input.apartmentIds.length > maxApartments) {
            fields.push({ field: "apartmentIds", reason: "TOO_MANY" });
        } else {
            input.apartmentIds.forEach((raw, index) => {
                const id = parseId(raw);
                if (id === null) fields.push({ field: `apartmentIds[${index}]`, reason: "INVALID_FORMAT" });
                else if (!apartmentIds.includes(id)) apartmentIds.push(id);
            });
        }
    } else if (audience === "ALL" && input.apartmentIds !== undefined) {
        fields.push({ field: "apartmentIds", reason: "NOT_ALLOWED_FOR_ALL" });
    }

    let expiresAt: Date | null = null;
    if (input.expiresAt !== undefined && input.expiresAt !== null) {
        const parsed = typeof input.expiresAt === "string" && /^\d{4}-\d{2}-\d{2}T/.test(input.expiresAt) ? new Date(input.expiresAt) : null;
        if (!parsed || !Number.isFinite(parsed.getTime())) fields.push({ field: "expiresAt", reason: "INVALID_FORMAT" });
        else if (parsed <= new Date()) fields.push({ field: "expiresAt", reason: "IN_THE_PAST" });
        else expiresAt = parsed;
    }

    const value: AnnouncementContent | null = title && content && audience
        ? { title, content, audience, apartmentIds, expiresAt }
        : null;
    return { fields, value };
}

function notFoundIds(missing: bigint[], ids: bigint[]): FieldError[] {
    return missing.map((id) => ({ field: `apartmentIds[${ids.indexOf(id)}]`, reason: "NOT_FOUND" }));
}

export async function create(user: UserProfile, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const { fields, value } = readContent(input, ["publish"]);
    if (input.publish !== undefined && typeof input.publish !== "boolean") fields.push({ field: "publish", reason: "INVALID_VALUE" });
    if (fields.length > 0 || !value) return { kind: "invalid-input", fields } as const;

    const result = await createAnnouncement({ ...value, publish: input.publish === true, actor: BigInt(user.id) });
    if (result.kind === "apartments-not-found") return { kind: "invalid-input", fields: notFoundIds(result.missing, value.apartmentIds) } as const;
    return { kind: "created", data: announcementData(result.announcement, true) } as const;
}

export async function editDraft(user: UserProfile, rawId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "announcement-not-found" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    // The whole content is sent again, so audience and apartment list never disagree.
    const { fields, value } = readContent(input, []);
    if (fields.length > 0 || !value) return { kind: "invalid-input", fields } as const;

    const result = await updateDraft(id, value);
    if (result.kind === "apartments-not-found") return { kind: "invalid-input", fields: notFoundIds(result.missing, value.apartmentIds) } as const;
    return result.kind === "ok" ? { kind: "ok", data: announcementData(result.announcement, true) } as const : result;
}

export async function publish(user: UserProfile, rawId: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "announcement-not-found" } as const;
    const result = await publishAnnouncement(id, BigInt(user.id));
    return result.kind === "ok" ? { kind: "ok", data: announcementData(result.announcement, true) } as const : result;
}

export async function archive(user: UserProfile, rawId: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "announcement-not-found" } as const;
    const result = await archiveAnnouncement(id);
    return result.kind === "ok" ? { kind: "ok", data: announcementData(result.announcement, true) } as const : result;
}

export async function read(user: UserProfile, rawId: unknown) {
    if (user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "announcement-not-found" } as const;
    const result = await markRead(BigInt(user.id), id);
    return result.kind === "ok" ? { kind: "ok", data: announcementData(result.announcement, false) } as const : result;
}

export async function getAnnouncements(user: UserProfile, query: Record<string, unknown>) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;
    const status = query.status === undefined ? null : query.status;
    // Homeowners only ever see published notices, so they cannot filter by status.
    if (status !== null && (scope.kind !== "admin" || typeof status !== "string" || !statuses.includes(status))) {
        return { kind: "invalid-input", fields: [{ field: "status", reason: "INVALID_VALUE" }] } as const;
    }
    const rows = await listAnnouncements(scope, status as string | null);
    return { kind: "ok", data: rows.map((row) => announcementData(row, scope.kind === "admin")) } as const;
}

export async function getAnnouncement(user: UserProfile, rawId: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "announcement-not-found" } as const;
    const row = await findAnnouncement(scope, id);
    return row ? { kind: "ok", data: announcementData(row, scope.kind === "admin") } as const : { kind: "announcement-not-found" } as const;
}
