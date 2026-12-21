import {
    createResidency,
    endResidency,
    listAvailableResidents,
    listResidencies,
    updateResident,
} from "../repositories/residency.repository.ts";
import type { ResidentRow, ResidencyRow } from "../repositories/residency.repository.ts";
import { asObject, businessDate, formatDateOnly, parseDateOnly, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

function apartmentScope(user: UserProfile) {
    if (user.role === "ADMIN") return { kind: "admin" } as const;
    if (user.role === "HOMEOWNER") return { kind: "homeowner", accountId: BigInt(user.id) } as const;
    return null;
}

function onlyFields(input: Record<string, unknown>, ...fields: string[]) {
    return Object.keys(input).every((key) => fields.includes(key));
}

function residentData(row: ResidentRow) {
    return {
        id: row.resident_id.toString(),
        fullName: row.full_name,
        phoneNumber: row.phone_number,
    };
}

function residencyData(row: ResidencyRow, showResident = true) {
    return {
        id: row.residency_id.toString(),
        apartmentId: row.apartment_id.toString(),
        moveInDate: formatDateOnly(row.move_in_date),
        moveOutDate: row.move_out_date === null ? null : formatDateOnly(row.move_out_date),
        residencyType: row.residency_type,
        resident: showResident ? residentData(row.resident) : null,
    };
}

export async function getApartmentResidencies(user: UserProfile, rawApartmentId: unknown, rawScope: unknown) {
    const scope = apartmentScope(user);
    if (!scope) return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const requestedScope = rawScope ?? "current";
    if (apartmentId === null || (requestedScope !== "current" && requestedScope !== "all")) {
        return { kind: "invalid-input" } as const;
    }

    const today = businessDate();
    const result = await listResidencies(apartmentId, scope, requestedScope === "current", today);
    if (result.kind !== "ok") return result;

    const data = result.rows.map((row) => {
        const isCurrent = row.move_in_date <= today && (!row.move_out_date || row.move_out_date > today);
        return residencyData(row, scope.kind === "admin" || isCurrent);
    });
    return { kind: "ok", data } as const;
}

export async function getAvailableResidents(user: UserProfile, rawApartmentId: unknown, rawName: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const name = rawName === undefined || rawName === "" ? "" : readText(rawName, 150);
    if (apartmentId === null || name === null) return { kind: "invalid-input" } as const;

    const result = await listAvailableResidents(apartmentId, businessDate(), name);
    if (result.kind !== "ok") return result;
    return { kind: "ok", data: result.rows.map(residentData) } as const;
}

function readMoveInResident(input: Record<string, unknown>) {
    const hasResidentId = Object.hasOwn(input, "residentId");
    const hasResident = Object.hasOwn(input, "resident");
    if (hasResidentId === hasResident) return null;

    if (hasResidentId) {
        const id = parseId(input.residentId);
        return id === null ? null : { kind: "existing", id } as const;
    }

    const resident = asObject(input.resident);
    if (!resident || !onlyFields(resident, "fullName", "phoneNumber")) return null;

    const fullName = readText(resident.fullName, 150);
    if (!fullName) return null;
    if (!Object.hasOwn(resident, "phoneNumber")) return { kind: "new", fullName } as const;

    const phoneNumber = readText(resident.phoneNumber, 30);
    return phoneNumber === null ? null : { kind: "new", fullName, phoneNumber } as const;
}

export async function recordMoveIn(user: UserProfile, rawApartmentId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const input = asObject(body);
    if (apartmentId === null || !input || !onlyFields(input, "residentId", "resident", "moveInDate", "residencyType")) {
        return { kind: "invalid-input" } as const;
    }

    const resident = readMoveInResident(input);
    const moveInDate = parseDateOnly(input.moveInDate);
    const residencyType = readText(input.residencyType, 50);
    if (!resident || !moveInDate || moveInDate > businessDate() || !residencyType) {
        return { kind: "invalid-input" } as const;
    }

    const result = await createResidency({ apartmentId, resident, moveInDate, residencyType });
    if (result.kind !== "created") return result;
    return { kind: "created", data: residencyData(result.row) } as const;
}

export async function editResidentProfile(
    user: UserProfile,
    rawApartmentId: unknown,
    rawResidentId: unknown,
    body: unknown,
) {
    const scope = apartmentScope(user);
    if (!scope) return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const residentId = parseId(rawResidentId);
    const input = asObject(body);
    if (apartmentId === null || residentId === null || !input ||
        !onlyFields(input, "fullName", "phoneNumber", "residencyType") || Object.keys(input).length === 0) {
        return { kind: "invalid-input" } as const;
    }

    const edits: { full_name?: string; phone_number?: string | null } = {};
    if (Object.hasOwn(input, "fullName")) {
        const fullName = readText(input.fullName, 150);
        if (!fullName) return { kind: "invalid-input" } as const;
        edits.full_name = fullName;
    }
    if (Object.hasOwn(input, "phoneNumber")) {
        const phoneNumber = readText(input.phoneNumber, 30);
        if (input.phoneNumber !== null && phoneNumber === null) return { kind: "invalid-input" } as const;
        edits.phone_number = phoneNumber;
    }

    const residencyType = Object.hasOwn(input, "residencyType") ? readText(input.residencyType, 50) : undefined;
    if (residencyType === null) return { kind: "invalid-input" } as const;

    const result = await updateResident(apartmentId, residentId, scope, edits, residencyType);
    if (result.kind !== "ok") return result;
    return { kind: "ok", data: residentData(result.row) } as const;
}

export async function recordMoveOut(
    user: UserProfile,
    rawApartmentId: unknown,
    rawResidencyId: unknown,
    body: unknown,
) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;

    const apartmentId = parseId(rawApartmentId);
    const residencyId = parseId(rawResidencyId);
    const input = asObject(body);
    const moveOutDate = parseDateOnly(input?.moveOutDate);
    if (apartmentId === null || residencyId === null || !input || !onlyFields(input, "moveOutDate") ||
        !moveOutDate || moveOutDate > businessDate()) {
        return { kind: "invalid-input" } as const;
    }

    const result = await endResidency(apartmentId, residencyId, moveOutDate);
    if (result.kind !== "ok") return result;
    return { kind: "ok", data: residencyData(result.row) } as const;
}
