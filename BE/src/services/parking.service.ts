import type { FieldError } from "../middleware/error-handler.ts";
import {
    checkIn,
    checkOut,
    createRegistration,
    ensureCarDetails,
    issuePass,
    listAreas,
    listAreaSpaces,
    listRegistrations,
    listSessions,
    reviewRegistration,
} from "../repositories/parking.repository.ts";
import type { RegistrationRow, SessionRow } from "../repositories/parking.repository.ts";
import {
    asObject, businessDate, formatDateOnly, formatPeriod, parseDateOnly, parseId, parsePeriod, readText, vietnamMonthStart,
} from "../utils/inputs.ts";
import type { UserProfile } from "./auth.service.ts";

const registrationStatuses = ["PENDING", "APPROVED", "REJECTED", "CANCELLED", "ENDED"];
/** Guards run the gate; admins can step in. */
const isGate = (user: UserProfile) => user.role === "ADMIN" || user.role === "GUARD";

/** "30a-123.45 " and "30A12345" are the same plate: upper case, no spaces, dots or dashes. */
export function normalizePlate(value: unknown) {
    if (typeof value !== "string") return null;
    const plate = value.toUpperCase().replace(/[\s.-]/g, "");
    return /^[A-Z0-9]{5,12}$/.test(plate) ? plate : null;
}

export async function ensureVehicleDetails(user: UserProfile, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const plate = normalizePlate(input.licensePlate);
    const brand = readText(input.brand, 100);
    const color = readText(input.color, 50);
    const fields: FieldError[] = [];
    if (!plate) fields.push({ field: "licensePlate", reason: input.licensePlate === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!brand) fields.push({ field: "brand", reason: input.brand === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!color) fields.push({ field: "color", reason: input.color === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!plate || !brand || !color) return { kind: "invalid-input", fields } as const;

    const vehicle = await ensureCarDetails({ plate, brand, color });
    if (!vehicle) return { kind: "vehicle-type-mismatch" } as const;
    return { kind: "ok", data: {
        licensePlate: vehicle.license_plate,
        vehicleType: vehicle.vehicle_type,
        brand: vehicle.brand,
        color: vehicle.color,
    } } as const;
}

function registrationData(row: RegistrationRow) {
    return {
        id: row.registration_id.toString(),
        status: row.status,
        apartmentId: row.apartment.apartment_id.toString(),
        apartmentNumber: row.apartment.apartment_number,
        vehicle: {
            licensePlate: row.vehicle.license_plate,
            vehicleType: row.vehicle.vehicle_type,
            brand: row.vehicle.brand,
            color: row.vehicle.color,
        },
        requestedStartDate: formatDateOnly(row.requested_start_date),
        submittedAt: row.submitted_at.toISOString(),
        reviewedAt: row.reviewed_at?.toISOString() ?? null,
        reviewNote: row.review_note,
        monthlyPasses: row.monthly_pass.map((p) => ({
            id: p.monthly_pass_id.toString(),
            passNumber: p.pass_number,
            validFrom: p.valid_from.toISOString(),
            validUntil: p.valid_until.toISOString(),
            status: p.administrative_status,
        })),
    };
}

function sessionData(row: SessionRow) {
    return {
        id: row.parking_session_id.toString(),
        licensePlate: row.vehicle.license_plate,
        vehicleType: row.vehicle.vehicle_type,
        areaId: row.parking_area.parking_area_id.toString(),
        areaCode: row.parking_area.area_code,
        spaceCode: row.parking_space_usage?.parking_space.space_code ?? null,
        ticket: { code: row.ticket_type.ticket_code, name: row.ticket_type.ticket_name },
        monthlyPass: row.monthly_pass ? { passNumber: row.monthly_pass.pass_number, validUntil: row.monthly_pass.valid_until.toISOString() } : null,
        entryTime: row.entry_time.toISOString(),
        exitTime: row.exit_time?.toISOString() ?? null,
        fee: row.parking_fee?.toFixed(0) ?? null,
        collectedAmount: row.collected_amount?.toFixed(0) ?? null,
        receiptNumber: row.receipt_number,
    };
}

// ---------- Chủ nhà đăng ký xe, Admin duyệt ----------

export async function register(user: UserProfile, body: unknown) {
    if (user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = [];
    const apartmentId = parseId(input.apartmentId);
    const plate = normalizePlate(input.licensePlate);
    const vehicleType = input.vehicleType === "CAR" ? "CAR" : null;
    const brand = input.brand === undefined || input.brand === null ? null : readText(input.brand, 100);
    const color = input.color === undefined || input.color === null ? null : readText(input.color, 50);
    const startDate = parseDateOnly(input.requestedStartDate);

    if (!apartmentId) fields.push({ field: "apartmentId", reason: input.apartmentId === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!plate) fields.push({ field: "licensePlate", reason: input.licensePlate === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!vehicleType) fields.push({ field: "vehicleType", reason: input.vehicleType === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (input.brand !== undefined && input.brand !== null && !brand) fields.push({ field: "brand", reason: "INVALID_LENGTH" });
    if (input.color !== undefined && input.color !== null && !color) fields.push({ field: "color", reason: "INVALID_LENGTH" });
    if (!startDate) fields.push({ field: "requestedStartDate", reason: input.requestedStartDate === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    else if (startDate < businessDate()) fields.push({ field: "requestedStartDate", reason: "BEFORE_TODAY" });
    if (fields.length > 0 || !apartmentId || !plate || !vehicleType || !startDate) return { kind: "invalid-input", fields } as const;

    const result = await createRegistration({ accountId: BigInt(user.id), apartmentId, plate, brand, color, startDate });
    return result.kind === "created" ? { kind: "created", data: registrationData(result.registration) } as const : result;
}

export async function getRegistrations(user: UserProfile, query: Record<string, unknown>) {
    if (user.role !== "ADMIN" && user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;
    const status = query.status === undefined ? null : query.status;
    if (status !== null && (typeof status !== "string" || !registrationStatuses.includes(status))) {
        return { kind: "invalid-input", fields: [{ field: "status", reason: "INVALID_VALUE" }] } as const;
    }
    // A transfer does not change who submitted an existing registration.
    const rows = await listRegistrations(user.role === "HOMEOWNER" ? BigInt(user.id) : null, status as string | null);
    return { kind: "ok", data: rows.map(registrationData) } as const;
}

export async function review(user: UserProfile, rawId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "registration-not-found" } as const;
    const input = asObject(body);
    const decision = input?.decision === "APPROVED" || input?.decision === "REJECTED" ? input.decision : null;
    const note = input?.note === undefined || input?.note === null ? null : readText(input.note, 500);

    const fields: FieldError[] = [];
    if (!decision) fields.push({ field: "decision", reason: input?.decision === undefined ? "REQUIRED" : "INVALID_VALUE" });
    if (decision === "REJECTED" && !note) fields.push({ field: "note", reason: "REQUIRED" });
    if (fields.length > 0 || !decision) return { kind: "invalid-input", fields } as const;

    const result = await reviewRegistration(id, BigInt(user.id), decision, note);
    return result.kind === "ok" ? { kind: "ok", data: registrationData(result.registration) } as const : result;
}

/** A pass covers one calendar month in Vietnam time: from the 1st at 00:00 to the next 1st. */
export async function createPass(user: UserProfile, rawId: unknown, body: unknown) {
    if (user.role !== "ADMIN") return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "registration-not-found" } as const;
    const input = asObject(body);
    const period = parsePeriod(input?.period);
    if (!period) return { kind: "invalid-input", fields: [{ field: "period", reason: input?.period === undefined ? "REQUIRED" : "INVALID_FORMAT" }] } as const;

    const next = new Date(period);
    next.setUTCMonth(next.getUTCMonth() + 1);

    const result = await issuePass({
        registrationId: id,
        validFrom: vietnamMonthStart(period),
        validUntil: vietnamMonthStart(next),
        passNumber: `VT-${formatPeriod(period).replace("-", "")}-${id.toString().padStart(6, "0")}`,
    });
    if (result.kind === "before-start-month") {
        return { kind: "invalid-input", fields: [{ field: "period", reason: "BEFORE_REQUESTED_START_MONTH" }] } as const;
    }
    if (result.kind !== "ok") return result;
    const data = registrationData(result.registration);
    return result.isNew ? { kind: "created", data } as const : { kind: "ok", data } as const;
}

// ---------- Bảo vệ: khu đỗ, xe vào, xe ra ----------

export async function getAreas(user: UserProfile) {
    if (!isGate(user) && user.role !== "HOMEOWNER") return { kind: "forbidden" } as const;
    const areas = await listAreas();
    return {
        kind: "ok",
        data: areas.map((a) => ({
            id: a.parking_area_id.toString(),
            code: a.area_code,
            name: a.area_name,
            floor: a.floor_label,
            vehicleType: a.allowed_vehicle_type,
            status: a.status,
            capacity: a.capacity,
            occupied: a.occupied,
            available: a.available,
        })),
    } as const;
}

export async function getAreaSpaces(user: UserProfile, rawAreaId: unknown) {
    if (!isGate(user)) return { kind: "forbidden" } as const;
    const areaId = parseId(rawAreaId);
    const spaces = areaId === null ? null : await listAreaSpaces(areaId);
    if (!spaces) return { kind: "map-area-not-found" } as const;
    return {
        kind: "ok",
        data: spaces.map((space) => ({
            code: space.space_code,
            vehicleType: space.allowed_vehicle_type,
            operationalStatus: space.operational_status,
            occupancyStatus: space.occupancy_status,
            mapX: space.map_x.toNumber(),
            mapY: space.map_y.toNumber(),
        })),
    } as const;
}

export async function enter(user: UserProfile, body: unknown) {
    if (!isGate(user)) return { kind: "forbidden" } as const;
    const input = asObject(body);
    if (!input) return { kind: "invalid-input", fields: [] } as const;

    const fields: FieldError[] = [];
    const plate = normalizePlate(input.licensePlate);
    const areaId = parseId(input.areaId);
    const vehicleType = input.vehicleType === "CAR" ? "CAR" : null;
    const spaceCode = input.spaceCode === undefined || input.spaceCode === null ? null : readText(input.spaceCode, 50);

    if (!plate) fields.push({ field: "licensePlate", reason: input.licensePlate === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (!areaId) fields.push({ field: "areaId", reason: input.areaId === undefined ? "REQUIRED" : "INVALID_FORMAT" });
    if (input.vehicleType !== undefined && !vehicleType) fields.push({ field: "vehicleType", reason: "INVALID_VALUE" });
    if (input.spaceCode !== undefined && input.spaceCode !== null && !spaceCode) fields.push({ field: "spaceCode", reason: "INVALID_LENGTH" });
    if (fields.length > 0 || !plate || !areaId) return { kind: "invalid-input", fields } as const;

    const result = await checkIn({ plate, vehicleType, areaId, spaceCode, actor: BigInt(user.id) });
    return result.kind === "created" ? { kind: "created", data: sessionData(result.session) } as const : result;
}

export async function exit(user: UserProfile, rawId: unknown) {
    if (!isGate(user)) return { kind: "forbidden" } as const;
    const id = parseId(rawId);
    if (id === null) return { kind: "session-not-found" } as const;
    const result = await checkOut(id, BigInt(user.id));
    return result.kind === "ok" ? { kind: "ok", data: sessionData(result.session) } as const : result;
}

export async function getSessions(user: UserProfile, query: Record<string, unknown>) {
    if (!isGate(user)) return { kind: "forbidden" } as const;
    const fields: FieldError[] = [];
    const open = query.open === undefined ? null : query.open === "true" ? true : query.open === "false" ? false : undefined;
    const areaId = query.areaId === undefined ? null : parseId(query.areaId);
    const plate = query.licensePlate === undefined ? null : normalizePlate(query.licensePlate);
    if (open === undefined) fields.push({ field: "open", reason: "INVALID_VALUE" });
    if (query.areaId !== undefined && !areaId) fields.push({ field: "areaId", reason: "INVALID_FORMAT" });
    if (query.licensePlate !== undefined && !plate) fields.push({ field: "licensePlate", reason: "INVALID_FORMAT" });
    if (fields.length > 0 || open === undefined) return { kind: "invalid-input", fields } as const;

    const rows = await listSessions({ open, areaId, plate });
    return { kind: "ok", data: rows.map(sessionData) } as const;
}
