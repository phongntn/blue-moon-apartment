import type { FieldError } from "../middleware/error-handler.ts";
import {
    addReply,
    changeStatus,
    createRequest,
    findRequest,
    listCategories,
    listRequests,
} from "../repositories/service-request.repository.ts";
import type { RequestRow, RequestScope } from "../repositories/service-request.repository.ts";
import { asObject, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

const statuses = ["NEW", "IN_PROGRESS", "RESOLVED", "REJECTED", "CANCELLED"];

/**
 * Who may move a request where. Admins take a new request into handling or
 * reject it, then resolve or reject it; a homeowner may withdraw a request
 * nobody has started on.
 */
const transitions: Record<string, Record<string, string[]>> = {
    ADMIN: { NEW: ["IN_PROGRESS", "REJECTED"], IN_PROGRESS: ["RESOLVED", "REJECTED"] },
    HOMEOWNER: { NEW: ["CANCELLED"] },
};
/** Final answers the homeowner reads on mobile must explain the result. */
const noteRequiredFor = ["RESOLVED", "REJECTED"];

function scopeOf(user: UserProfile): RequestScope | null {
    if (user.role === "ADMIN") return { kind: "admin" };
    if (user.role === "HOMEOWNER") return { kind: "homeowner", accountId: BigInt(user.id) };
    return null;
}

function requestSummary(row: RequestRow) {
    const last = row.request_history.at(-1);
    return {
        id: row.request_id.toString(),
        requestNumber: row.request_number,
        title: row.title,
        status: row.current_status,
        category: { id: row.request_category.category_id.toString(), code: row.request_category.category_code, name: row.request_category.category_name },
        apartmentId: row.apartment_id?.toString() ?? null,
        apartmentNumber: row.apartment?.apartment_number ?? null,
        submittedBy: { id: row.user_account.account_id.toString(), displayName: row.user_account.display_name },
        submittedAt: row.submitted_at.toISOString(),
        lastUpdatedAt: (last?.recorded_at ?? row.submitted_at).toISOString(),
        closedAt: row.closed_at?.toISOString() ?? null,
    };
}

function requestDetail(row: RequestRow) {
    return {
        ...requestSummary(row),
        description: row.description,
        history: row.request_history.map((h) => ({
            id: h.history_id.toString(),
            action: h.action_type,
            previousStatus: h.previous_status,
            newStatus: h.new_status,
            content: h.response_content,
            recordedAt: h.recorded_at.toISOString(),
            recordedBy: { id: h.user_account.account_id.toString(), displayName: h.user_account.display_name, role: h.user_account.role.role_code },
        })),
    };
}

export async function getCategories(user: UserProfile) {
    if (!scopeOf(user)) return { kind: "forbidden" } as const;
    const rows = await listCategories();
    return {
        kind: "ok",
        data: rows.map((c) => ({ id: c.category_id.toString(), code: c.category_code, name: c.category_name, description: c.description })),
    } as const;
}

export async function submitRequest(user: UserProfile, body: unknown) {
    if (user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = Object.keys(input)
        .filter((key) => !["apartmentId", "categoryId", "title", "description"].includes(key))
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));
    const apartmentId = parseId(input.apartmentId);
    const categoryId = parseId(input.categoryId);
    const title = readText(input.title, 250);
    const description = readText(input.description, 4000);
    const check = (field: string, ok: unknown, reason = "INVALID_FORMAT") => {
        if (!ok) fields.push({ field, reason: input[field] === undefined ? "REQUIRED" : reason });
    };
    check("apartmentId", apartmentId);
    check("categoryId", categoryId);
    check("title", title, "INVALID_LENGTH");
    check("description", description, "INVALID_LENGTH");
    if (fields.length > 0 || !apartmentId || !categoryId || !title || !description) {
        return { kind: "invalid-input", fields } as const;
    }

    const result = await createRequest({ accountId: BigInt(user.id), apartmentId, categoryId, title, description });
    return result.kind === "created" ? { kind: "created", data: requestDetail(result.request) } as const : result;
}

export async function getRequests(user: UserProfile, query: Record<string, unknown>) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;

    const fields: FieldError[] = [];
    const status = query.status === undefined ? null : query.status;
    if (status !== null && (typeof status !== "string" || !statuses.includes(status))) fields.push({ field: "status", reason: "INVALID_VALUE" });
    const categoryId = query.categoryId === undefined ? null : parseId(query.categoryId);
    if (query.categoryId !== undefined && categoryId === null) fields.push({ field: "categoryId", reason: "INVALID_FORMAT" });
    const apartmentId = query.apartmentId === undefined ? null : parseId(query.apartmentId);
    if (query.apartmentId !== undefined && apartmentId === null) fields.push({ field: "apartmentId", reason: "INVALID_FORMAT" });
    if (fields.length > 0) return { kind: "invalid-input", fields } as const;

    const rows = await listRequests(scope, { status: status as string | null, categoryId, apartmentId });
    return { kind: "ok", data: rows.map(requestSummary) } as const;
}

export async function getRequest(user: UserProfile, rawId: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;
    const requestId = parseId(rawId);
    if (requestId === null) return { kind: "request-not-found" } as const;

    // Another homeowner's request looks the same as one that does not exist.
    const row = await findRequest(scope, requestId);
    return row ? { kind: "ok", data: requestDetail(row) } as const : { kind: "request-not-found" } as const;
}

export async function updateStatus(user: UserProfile, rawId: unknown, body: unknown) {
    const scope = scopeOf(user);
    if (!scope) return { kind: "forbidden" } as const;
    const requestId = parseId(rawId);
    if (requestId === null) return { kind: "request-not-found" } as const;

    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;
    const fields: FieldError[] = [];
    const status = typeof input.status === "string" && statuses.includes(input.status) ? input.status : null;
    const expectedStatus = typeof input.expectedStatus === "string" && statuses.includes(input.expectedStatus) ? input.expectedStatus : null;
    const note = input.note === undefined || input.note === null ? null : readText(input.note, 2000);
    if (!status) fields.push({ field: "status", reason: input.status === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (!expectedStatus) fields.push({ field: "expectedStatus", reason: input.expectedStatus === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (input.note !== undefined && input.note !== null && !note) fields.push({ field: "note", reason: "INVALID_LENGTH" });
    if (status && noteRequiredFor.includes(status) && (input.note === undefined || input.note === null)) fields.push({ field: "note", reason: "REQUIRED" });
    if (fields.length > 0 || !status || !expectedStatus) return { kind: "invalid-input", fields } as const;

    const allowed = transitions[user.role] ?? {};
    const result = await changeStatus({
        scope,
        requestId,
        actor: BigInt(user.id),
        status,
        expectedStatus,
        note,
        isAllowed: (from, to) => allowed[from]?.includes(to) ?? false,
    });
    return result.kind === "ok" ? { kind: "ok", data: requestDetail(result.request) } as const : result;
}

export async function reply(user: UserProfile, rawId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const requestId = parseId(rawId);
    if (requestId === null) return { kind: "request-not-found" } as const;
    const content = readText(asObject(body)?.content, 2000);
    if (!content) return { kind: "invalid-input", fields: [{ field: "content", reason: "REQUIRED" }] } as const;

    const result = await addReply(requestId, BigInt(user.id), content);
    return result.kind === "created" ? { kind: "created", data: requestDetail(result.request) } as const : result;
}
