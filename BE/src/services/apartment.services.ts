import {
    findApartmentByIdForAdmin,
    findApartmentByIdForHomeowner,
    findApartmentsForAdmin,
    findApartmentsForHomeowner,
    changeApartmentStatus,
    findApartmentStatusHistory,
} from "../repositories/apartment.repository.ts";

import { findCurrentOwnershipForApartment } from "../repositories/ownership.repository.ts";
import { asObject, parseId } from "../utils/inputs.ts";

import type {
    HomeownerScope,
    ApartmentStatusHistoryRow,
} from "../repositories/apartment.repository.ts";
import type { UserProfile } from "./auth.service.ts";

type ApartmentSummaryRow = Awaited<
    ReturnType<typeof findApartmentsForHomeowner>
>[number];

function toApartmentSummary(row: ApartmentSummaryRow) {
    return {
        id: row.apartment_id.toString(),
        apartmentNumber: row.apartment_number,
        floorNumber: row.floor_number,
        area: row.area.toFixed(2),
    };
}

function createHomeownerScope(user: UserProfile): HomeownerScope {
    return {
        kind: "homeowner",
        accountId: BigInt(user.id),
        now: new Date(),
    };
}

export async function getApartments(user: UserProfile) {
    if (user.role !== "ADMIN" && user.role !== "HOMEOWNER") {
        return { kind: "forbidden" } as const;
    }

    const rows =
        user.role === "ADMIN"
            ? await findApartmentsForAdmin()
            : await findApartmentsForHomeowner(createHomeownerScope(user));

    return {
        kind: "ok",
        data: rows.map(toApartmentSummary),
    } as const;
}

export async function getApartmentDetail(user: UserProfile, rawId: unknown) {
    if (user.role !== "ADMIN" && user.role !== "HOMEOWNER") {
        return { kind: "forbidden" } as const;
    }

    if (typeof rawId !== "string" || !/^[1-9]\d{0,18}$/.test(rawId)) {
        return { kind: "invalid-id" } as const;
    }

    const apartmentId = BigInt(rawId);

    if (apartmentId > 9_223_372_036_854_775_807n) {
        return { kind: "invalid-id" } as const;
    }

    const row =
        user.role === "ADMIN"
            ? await findApartmentByIdForAdmin(apartmentId)
            : await findApartmentByIdForHomeowner(
                  apartmentId,
                  createHomeownerScope(user),
              );

    if (row === null) {
        return { kind: "not-found" } as const;
    }

    const data = {
        ...toApartmentSummary(row),
        bedroomCount: row.bedroom_count,
        saleStatus: row.sale_status,
        handoverStatus: row.handover_status,
    };

    if (user.role === "ADMIN") {
        const current = await findCurrentOwnershipForApartment(
            apartmentId,
            new Date(),
        );
        if (!current) {
            return { kind: "ok", data: { ...data, currentOwnership: null } } as const;
        }

        const owner = current.user_account_ownership_assignment_homeowner_account_idTouser_account;

        return {
            kind: "ok",
            data: {
                ...data,
                currentOwnership: {
                    assignmentId: current.assignment_id.toString(),
                    homeownerAccountId: current.homeowner_account_id.toString(),
                    displayName: owner.display_name,
                    username: owner.username,
                    email: owner.email,
                    phoneNumber: owner.phone_number,
                    status: owner.status,
                },
            },
        } as const;
    }

    return { kind: "ok", data } as const;
}

function statusHistoryData(row: ApartmentStatusHistoryRow) {
    return {
        id: row.history_id.toString(),
        changeType: row.change_type,
        previousStatus: row.previous_status,
        newStatus: row.new_status,
        changedAt: row.changed_at.toISOString(),
    };
}

export async function updateApartmentStatus(
    user: UserProfile,
    rawId: unknown,
    body: unknown,
) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawId);
    if (apartmentId === null) return { kind: "invalid-id" } as const;

    const input = asObject(body);
    if (!input) return { kind: "invalid-input" } as const;

    const hasSale = Object.hasOwn(input, "saleStatus");
    const hasHandover = Object.hasOwn(input, "handoverStatus");
    if (hasSale === hasHandover) return { kind: "invalid-input" } as const;

    const field = hasSale ? "saleStatus" : "handoverStatus";
    if (Object.keys(input).some((key) => key !== field && key !== "expected")) {
        return { kind: "invalid-input" } as const;
    }

    const allowed = hasSale
        ? ["UNSOLD", "SOLD"]
        : ["NOT_HANDED_OVER", "HANDED_OVER"];
    const next = input[field];
    const expected = input.expected;
    if (
        typeof next !== "string" ||
        !allowed.includes(next) ||
        typeof expected !== "string" ||
        !allowed.includes(expected)
    ) {
        return { kind: "invalid-input" } as const;
    }

    const result = await changeApartmentStatus({
        apartmentId,
        actorId: BigInt(user.id),
        changeType: hasSale ? "SALE_STATUS" : "HANDOVER_STATUS",
        expected,
        next,
    });
    if (result.kind !== "ok") return result;

    return {
        kind: "ok",
        data: {
            id: apartmentId.toString(),
            saleStatus: result.apartment.sale_status,
            handoverStatus: result.apartment.handover_status,
            change: statusHistoryData(result.change),
        },
    } as const;
}

export async function getApartmentStatusHistory(
    user: UserProfile,
    rawId: unknown,
) {
    if (user.role !== "ADMIN" && user.role !== "HOMEOWNER") {
        return { kind: "forbidden" } as const;
    }

    const apartmentId = parseId(rawId);
    if (apartmentId === null) return { kind: "invalid-id" } as const;

    const rows = await findApartmentStatusHistory(
        apartmentId,
        user.role === "HOMEOWNER" ? BigInt(user.id) : null,
    );
    if (rows.length === 0) return { kind: "not-found" } as const;

    return {
        kind: "ok",
        data: rows
            .filter((row) => row.history_id !== null)
            .map(statusHistoryData),
    } as const;
}
