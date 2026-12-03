import {
    findApartmentByIdForAdmin,
    findApartmentByIdForHomeowner,
    findApartmentsForAdmin,
    findApartmentsForHomeowner,
} from "../repositories/apartment.repository.ts";

import { findCurrentOwnershipForApartment } from "../repositories/ownership.repository.ts";

import type { HomeownerScope } from "../repositories/apartment.repository.ts";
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

        return {
            kind: "ok",
            data: {
                ...data,
                currentOwnership: current
                    ? {
                          assignmentId: current.assignment_id.toString(),
                          homeownerAccountId:
                              current.homeowner_account_id.toString(),
                      }
                    : null,
            },
        } as const;
    }

    return { kind: "ok", data } as const;
}
