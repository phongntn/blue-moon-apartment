import type { FieldError } from "../middleware/error-handler.ts";
import { changeFacilityStatus, createFacility, findFacility, listFacilities } from "../repositories/facility.repository.ts";
import type { FacilityRow } from "../repositories/facility.repository.ts";
import { asObject, formatDateOnly, parseDateOnly, parseId, readText } from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

export const facilityStatuses = ["OPERATIONAL", "MAINTENANCE", "BROKEN", "OUT_OF_SERVICE"];
export const facilityTypes = ["ELEVATOR", "WATER_PUMP", "GENERATOR", "FIRE_SAFETY", "CAMERA", "LIGHTING", "OTHER"];
/** A breakdown or taking a facility out of service must say why. */
const noteRequiredFor = ["BROKEN", "OUT_OF_SERVICE"];

/** Staff who look after facilities may change their status. */
const canUpdate = (user: UserProfile) => user.role === "ADMIN" || user.role === "TECHNICIAN";
/** Homeowners may see whether a facility works, without who changed it. */
const canRead = (user: UserProfile) => canUpdate(user) || user.role === "HOMEOWNER";

function historyData(h: FacilityRow["facility_status_history"][number]) {
    return {
        id: h.history_id.toString(),
        previousStatus: h.previous_status,
        newStatus: h.new_status,
        changedAt: h.changed_at.toISOString(),
        note: h.note,
        changedBy: { id: h.user_account.account_id.toString(), displayName: h.user_account.display_name, role: h.user_account.role.role_code },
    };
}

function facilityData(row: FacilityRow, user: UserProfile, withHistory: boolean) {
    const staff = canUpdate(user);
    const latest = row.facility_status_history[0];
    return {
        id: row.facility_id.toString(),
        code: row.facility_code,
        name: row.facility_name,
        type: row.facility_type,
        location: row.location_description,
        status: row.current_status,
        installedOn: row.installed_on ? formatDateOnly(row.installed_on) : null,
        statusChangedAt: latest?.changed_at.toISOString() ?? null,
        lastChange: staff && latest ? historyData(latest) : null,
        ...(withHistory ? { history: staff ? row.facility_status_history.map(historyData) : null } : {}),
    };
}

export async function getFacilities(user: UserProfile, query: Record<string, unknown>) {
    if (!canRead(user)) return { kind: "forbidden" } as const;
    const fields: FieldError[] = [];
    const status = query.status === undefined ? null : query.status;
    const type = query.type === undefined ? null : query.type;
    if (status !== null && (typeof status !== "string" || !facilityStatuses.includes(status))) fields.push({ field: "status", reason: "INVALID_VALUE" });
    if (type !== null && (typeof type !== "string" || !facilityTypes.includes(type))) fields.push({ field: "type", reason: "INVALID_VALUE" });
    if (fields.length > 0) return { kind: "invalid-input", fields } as const;

    const rows = await listFacilities({ status: status as string | null, type: type as string | null });
    return { kind: "ok", data: rows.map((row) => facilityData(row, user, false)) } as const;
}

export async function getFacility(user: UserProfile, rawId: unknown) {
    if (!canRead(user)) return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    const row = id === null ? null : await findFacility(id);
    return row ? { kind: "ok", data: facilityData(row, user, true) } as const : { kind: "facility-not-found" } as const;
}

export async function addFacility(user: UserProfile, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = Object.keys(input)
        .filter((key) => !["code", "name", "type", "location", "installedOn", "status", "note"].includes(key))
        .map((field) => ({ field, reason: "UNKNOWN_FIELD" }));
    const code = typeof input.code === "string" && /^[A-Z0-9][A-Z0-9_-]{1,49}$/.test(input.code.trim()) ? input.code.trim() : null;
    const name = readText(input.name, 150);
    const location = readText(input.location, 500);
    const type = typeof input.type === "string" && facilityTypes.includes(input.type) ? input.type : null;
    const status = input.status === undefined ? "OPERATIONAL" : typeof input.status === "string" && facilityStatuses.includes(input.status) ? input.status : null;
    const installedOn = input.installedOn === undefined || input.installedOn === null ? null : parseDateOnly(input.installedOn);
    const note = input.note === undefined || input.note === null ? null : readText(input.note, 1000);

    if (!code) fields.push({ field: "code", reason: input.code === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!name) fields.push({ field: "name", reason: input.name === undefined ? "REQUIRED" : "INVALID_LENGTH" });
    if (!type) fields.push({ field: "type", reason: input.type === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (!location) fields.push({ field: "location", reason: input.location === undefined ? "REQUIRED" : "INVALID_LENGTH" });
    if (!status) fields.push({ field: "status", reason: "INVALID_VALUE" });
    if (input.installedOn !== undefined && input.installedOn !== null && !installedOn) fields.push({ field: "installedOn", reason: "INVALID_FORMAT" });
    if (input.note !== undefined && input.note !== null && !note) fields.push({ field: "note", reason: "INVALID_LENGTH" });
    if (status && noteRequiredFor.includes(status) && !note) fields.push({ field: "note", reason: "REQUIRED" });
    if (fields.length > 0 || !code || !name || !type || !location || !status) return { kind: "invalid-input", fields } as const;

    const result = await createFacility({ code, name, type, location, installedOn, status, note, actor: BigInt(user.id) });
    return result.kind === "created" ? { kind: "created", data: facilityData(result.facility, user, true) } as const : result;
}

export async function updateStatus(user: UserProfile, rawId: unknown, body: unknown) {
    if (!canUpdate(user)) return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "facility-not-found" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = [];
    const status = typeof input.status === "string" && facilityStatuses.includes(input.status) ? input.status : null;
    const expectedStatus = typeof input.expectedStatus === "string" && facilityStatuses.includes(input.expectedStatus) ? input.expectedStatus : null;
    const note = input.note === undefined || input.note === null ? null : readText(input.note, 1000);
    if (!status) fields.push({ field: "status", reason: input.status === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (!expectedStatus) fields.push({ field: "expectedStatus", reason: input.expectedStatus === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (input.note !== undefined && input.note !== null && !note) fields.push({ field: "note", reason: "INVALID_LENGTH" });
    else if (status && noteRequiredFor.includes(status) && !note) fields.push({ field: "note", reason: "REQUIRED" });
    if (fields.length > 0 || !status || !expectedStatus) return { kind: "invalid-input", fields } as const;

    const result = await changeFacilityStatus({ facilityId: id, status, expectedStatus, note, actor: BigInt(user.id) });
    return result.kind === "ok" ? { kind: "ok", data: facilityData(result.facility, user, true) } as const : result;
}
