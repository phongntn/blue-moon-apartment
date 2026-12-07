import { randomUUID } from "node:crypto";
import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { ownedApartmentIds } from "./payment.repository.ts";

type Tx = Prisma.TransactionClient;

/** Who is asking: admins see every request, homeowners only those they submitted. */
export type RequestScope = { kind: "admin" } | { kind: "homeowner"; accountId: bigint };

export const finalStatuses = ["RESOLVED", "REJECTED", "CANCELLED"];

const requestSelect = {
    request_id: true,
    request_number: true,
    title: true,
    description: true,
    submitted_at: true,
    current_status: true,
    closed_at: true,
    submitted_by_account_id: true,
    apartment_id: true,
    apartment: { select: { apartment_number: true } },
    request_category: { select: { category_id: true, category_code: true, category_name: true } },
    user_account: { select: { account_id: true, display_name: true } },
    request_history: {
        select: {
            history_id: true,
            action_type: true,
            previous_status: true,
            new_status: true,
            response_content: true,
            recorded_at: true,
            user_account: { select: { account_id: true, display_name: true, role: { select: { role_code: true } } } },
        },
        orderBy: { history_id: "asc" },
    },
} as const;

export type RequestRow = Prisma.service_requestGetPayload<{ select: typeof requestSelect }>;

export function listCategories() {
    return prisma.request_category.findMany({
        where: { status: "ACTIVE" },
        orderBy: { category_id: "asc" },
        select: { category_id: true, category_code: true, category_name: true, description: true },
    });
}

type CreateInput = {
    accountId: bigint;
    apartmentId: bigint;
    categoryId: bigint;
    title: string;
    description: string;
};

export function createRequest(input: CreateInput) {
    return prisma.$transaction(async (tx) => {
        const category = await tx.request_category.findUnique({
            where: { category_id: input.categoryId },
            select: { status: true },
        });
        if (!category || category.status !== "ACTIVE") return { kind: "category-not-found" } as const;

        const owned = await ownedApartmentIds(tx, input.accountId);
        if (!owned.includes(input.apartmentId)) return { kind: "apartment-not-owned" } as const;

        const now = new Date();
        // The readable number needs the id, so insert with a placeholder and rename.
        const created = await tx.service_request.create({
            data: {
                submitted_by_account_id: input.accountId,
                category_id: input.categoryId,
                apartment_id: input.apartmentId,
                request_number: `TMP-${randomUUID()}`,
                title: input.title,
                description: input.description,
                submitted_at: now,
                current_status: "NEW",
            },
            select: { request_id: true },
        });
        await tx.service_request.update({
            where: { request_id: created.request_id },
            data: { request_number: `PA-${created.request_id.toString().padStart(6, "0")}` },
        });
        await tx.request_history.create({
            data: {
                request_id: created.request_id,
                recorded_by_account_id: input.accountId,
                action_type: "SUBMITTED",
                new_status: "NEW",
                recorded_at: now,
            },
        });
        const request = await tx.service_request.findUniqueOrThrow({
            where: { request_id: created.request_id },
            select: requestSelect,
        });
        return { kind: "created", request } as const;
    });
}

function scopeWhere(scope: RequestScope): Prisma.service_requestWhereInput {
    return scope.kind === "homeowner" ? { submitted_by_account_id: scope.accountId } : {};
}

type ListFilters = { status: string | null; categoryId: bigint | null; apartmentId: bigint | null };

export function listRequests(scope: RequestScope, filters: ListFilters) {
    return prisma.service_request.findMany({
        where: {
            ...scopeWhere(scope),
            ...(filters.status ? { current_status: filters.status } : {}),
            ...(filters.categoryId ? { category_id: filters.categoryId } : {}),
            ...(filters.apartmentId ? { apartment_id: filters.apartmentId } : {}),
        },
        orderBy: { request_id: "desc" },
        select: requestSelect,
    });
}

export function findRequest(scope: RequestScope, requestId: bigint) {
    return prisma.service_request.findFirst({
        where: { request_id: requestId, ...scopeWhere(scope) },
        select: requestSelect,
    });
}

async function lockRequest(tx: Tx, scope: RequestScope, requestId: bigint) {
    const rows = await tx.$queryRaw<{ request_id: bigint }[]>`
        SELECT request_id FROM blue_moon.service_request WHERE request_id = ${requestId} FOR UPDATE
    `;
    if (rows.length === 0) return null;
    return tx.service_request.findFirst({ where: { request_id: requestId, ...scopeWhere(scope) }, select: requestSelect });
}

type StatusInput = {
    scope: RequestScope;
    requestId: bigint;
    actor: bigint;
    status: string;
    /** The status the user saw when they pressed the button. */
    expectedStatus: string;
    note: string | null;
    isAllowed: (from: string, to: string) => boolean;
};

export function changeStatus(input: StatusInput) {
    return prisma.$transaction(async (tx) => {
        const request = await lockRequest(tx, input.scope, input.requestId);
        if (!request) return { kind: "request-not-found" } as const;

        const current = request.current_status;
        // The same change sent again (for example after a timeout) is already done.
        if (current === input.status && input.expectedStatus !== current) {
            const last = request.request_history.at(-1);
            if (last?.new_status === input.status && last.user_account.account_id === input.actor) {
                return { kind: "ok", request } as const;
            }
        }
        if (current !== input.expectedStatus) return { kind: "status-changed", current } as const;
        if (!input.isAllowed(current, input.status)) return { kind: "transition-not-allowed", current } as const;

        const now = new Date();
        await tx.service_request.update({
            where: { request_id: input.requestId },
            data: {
                current_status: input.status,
                closed_at: finalStatuses.includes(input.status) ? now : null,
            },
        });
        await tx.request_history.create({
            data: {
                request_id: input.requestId,
                recorded_by_account_id: input.actor,
                action_type: "STATUS_CHANGED",
                previous_status: current,
                new_status: input.status,
                response_content: input.note,
                recorded_at: now,
            },
        });
        const updated = await tx.service_request.findUniqueOrThrow({ where: { request_id: input.requestId }, select: requestSelect });
        return { kind: "ok", request: updated } as const;
    });
}

export function addReply(requestId: bigint, actor: bigint, content: string) {
    return prisma.$transaction(async (tx) => {
        const request = await lockRequest(tx, { kind: "admin" }, requestId);
        if (!request) return { kind: "request-not-found" } as const;
        if (finalStatuses.includes(request.current_status)) {
            return { kind: "request-closed", current: request.current_status } as const;
        }

        await tx.request_history.create({
            data: { request_id: requestId, recorded_by_account_id: actor, action_type: "REPLIED", response_content: content },
        });
        const updated = await tx.service_request.findUniqueOrThrow({ where: { request_id: requestId }, select: requestSelect });
        return { kind: "created", request: updated } as const;
    });
}
