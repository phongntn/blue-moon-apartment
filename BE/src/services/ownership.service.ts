import {
    createInitialOwnership,
    transferOwnership,
} from "../repositories/ownership.repository.ts";
import type { UserProfile } from "./auth.service.ts";

function parseDbId(value: unknown): bigint | null {
    if (typeof value !== "string" || !/^[1-9]\d{0,18}$/.test(value)) {
        return null;
    }

    const id = BigInt(value);
    return id <= 9_223_372_036_854_775_807n ? id : null;
}

export async function assignInitialOwner(
    user: UserProfile,
    rawApartmentId: unknown,
    body: unknown,
) {
    if (user.role !== "ADMIN") {
        return { kind: "forbidden" } as const;
    }

    const apartmentId = parseDbId(rawApartmentId);
    if (apartmentId === null) {
        return { kind: "invalid-apartment-id" } as const;
    }

    if (body === null || typeof body !== "object" || Array.isArray(body)) {
        return { kind: "invalid-input" } as const;
    }

    const input = body as Record<string, unknown>;
    const homeownerAccountId = parseDbId(input.homeownerAccountId);
    const reason = typeof input.reason === "string" ? input.reason.trim() : "";

    if (
        homeownerAccountId === null ||
        reason.length === 0 ||
        reason.length > 500
    ) {
        return { kind: "invalid-input" } as const;
    }

    const result = await createInitialOwnership({
        apartmentId,
        homeownerAccountId,
        createdByAccountId: BigInt(user.id),
        reason,
    });

    if (result.kind !== "created") {
        return result;
    }

    const row = result.assignment;
    return {
        kind: "created",
        data: {
            id: row.assignment_id.toString(),
            apartmentId: row.apartment_id.toString(),
            homeownerAccountId: row.homeowner_account_id.toString(),
            createdByAccountId: row.created_by_account_id.toString(),
            effectiveFrom: row.effective_from.toISOString(),
            effectiveUntil: row.effective_until?.toISOString() ?? null,
            reason,
        },
    } as const;
}

export async function transferApartmentOwner(
    user: UserProfile,
    rawApartmentId: unknown,
    body: unknown,
) {
    if (user.role !== "ADMIN") {
        return { kind: "forbidden" } as const;
    }

    const apartmentId = parseDbId(rawApartmentId);
    if (apartmentId === null) {
        return { kind: "invalid-apartment-id" } as const;
    }

    if (body === null || typeof body !== "object" || Array.isArray(body)) {
        return { kind: "invalid-input" } as const;
    }

    const input = body as Record<string, unknown>;
    const expectedAssignmentId = parseDbId(input.expectedAssignmentId);
    const homeownerAccountId = parseDbId(input.homeownerAccountId);
    const reason = typeof input.reason === "string" ? input.reason.trim() : "";

    if (
        expectedAssignmentId === null ||
        homeownerAccountId === null ||
        reason.length === 0 ||
        reason.length > 500
    ) {
        return { kind: "invalid-input" } as const;
    }

    const result = await transferOwnership({
        apartmentId,
        expectedAssignmentId,
        homeownerAccountId,
        createdByAccountId: BigInt(user.id),
        reason,
    });

    if (result.kind !== "created") {
        return result;
    }

    const row = result.assignment;

    return {
        kind: "created",
        data: {
            id: row.assignment_id.toString(),
            previousAssignmentId: result.previousAssignmentId.toString(),
            apartmentId: row.apartment_id.toString(),
            homeownerAccountId: row.homeowner_account_id.toString(),
            createdByAccountId: row.created_by_account_id.toString(),
            effectiveFrom: row.effective_from.toISOString(),
            effectiveUntil: null,
            reason,
        },
    } as const;
}
