import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";
import { monthlyPassPeriodStart, vietnamMonthStart } from "../utils/inputs.ts";
import { findCurrentOwnershipForApartment, lockApartmentsForOwnership } from "./ownership.repository.ts";

type Tx = Prisma.TransactionClient;

function isUniqueConflict(error: unknown) {
    return error instanceof Prisma.PrismaClientKnownRequestError && error.code === "P2002";
}

/** Create a car profile or fill fields that have not been recorded yet. */
export async function ensureCarDetails(input: { plate: string; brand: string; color: string }) {
    const rows = await prisma.$queryRaw<{
        license_plate: string; vehicle_type: string; brand: string; color: string;
    }[]>`
        INSERT INTO blue_moon.vehicle AS existing (license_plate, vehicle_type, brand, color)
        VALUES (${input.plate}, 'CAR', ${input.brand}, ${input.color})
        ON CONFLICT (license_plate) DO UPDATE SET
            brand = CASE WHEN existing.brand IS NULL OR btrim(existing.brand) = ''
                THEN EXCLUDED.brand ELSE existing.brand END,
            color = CASE WHEN existing.color IS NULL OR btrim(existing.color) = ''
                THEN EXCLUDED.color ELSE existing.color END
        WHERE existing.vehicle_type = 'CAR'
        RETURNING license_plate, vehicle_type, brand, color
    `;
    return rows[0] ?? null;
}

// ---------- Đăng ký xe và vé tháng ----------

const registrationSelect = {
    registration_id: true,
    status: true,
    submitted_at: true,
    requested_start_date: true,
    reviewed_at: true,
    review_note: true,
    submitted_by_account_id: true,
    apartment: { select: { apartment_id: true, apartment_number: true } },
    vehicle: { select: { vehicle_id: true, license_plate: true, vehicle_type: true, brand: true, color: true } },
    monthly_pass: {
        select: { monthly_pass_id: true, pass_number: true, valid_from: true, valid_until: true, administrative_status: true },
        orderBy: { valid_from: "asc" },
    },
} as const;

export type RegistrationRow = Prisma.parking_registrationGetPayload<{ select: typeof registrationSelect }>;

type RegistrationInput = {
    accountId: bigint;
    apartmentId: bigint;
    plate: string;
    brand: string | null;
    color: string | null;
    startDate: Date;
};

export async function createRegistration(input: RegistrationInput) {
    try {
        return await prisma.$transaction(async (tx) => {
            await lockApartmentsForOwnership(tx, [input.apartmentId]);
            const now = new Date();
            const ownership = await findCurrentOwnershipForApartment(input.apartmentId, now, tx);
            if (ownership?.homeowner_account_id !== input.accountId) return { kind: "apartment-not-owned" } as const;

            // A plate is one vehicle: reuse it if it is already known.
            let vehicle = await tx.vehicle.findUnique({ where: { license_plate: input.plate } });
            if (vehicle && vehicle.vehicle_type !== "CAR") return { kind: "vehicle-type-mismatch" } as const;
            if (!vehicle) {
                vehicle = await tx.vehicle.create({
                    data: { license_plate: input.plate, vehicle_type: "CAR", brand: input.brand, color: input.color },
                });
            }

            const registration = await tx.parking_registration.create({
                data: {
                    apartment_id: input.apartmentId,
                    vehicle_id: vehicle.vehicle_id,
                    submitted_by_account_id: input.accountId,
                    submitted_at: now,
                    requested_start_date: input.startDate,
                    status: "PENDING",
                },
                select: registrationSelect,
            });
            return { kind: "created", registration } as const;
        }, { isolationLevel: Prisma.TransactionIsolationLevel.ReadCommitted });
    } catch (error) {
        // uq_registration_active_vehicle: the vehicle already waits or is approved.
        if (isUniqueConflict(error)) return { kind: "registration-exists" } as const;
        throw error;
    }
}

export function listRegistrations(submittedBy: bigint | null, status: string | null) {
    return prisma.parking_registration.findMany({
        where: {
            ...(submittedBy === null ? {} : { submitted_by_account_id: submittedBy }),
            ...(status ? { status } : {}),
        },
        orderBy: { registration_id: "desc" },
        select: registrationSelect,
    });
}

async function lockRegistration(tx: Tx, id: bigint) {
    const rows = await tx.$queryRaw<{ registration_id: bigint }[]>`
        SELECT registration_id FROM blue_moon.parking_registration WHERE registration_id = ${id} FOR UPDATE
    `;
    if (rows.length === 0) return null;
    return tx.parking_registration.findUniqueOrThrow({ where: { registration_id: id }, select: registrationSelect });
}

export function reviewRegistration(id: bigint, actor: bigint, decision: "APPROVED" | "REJECTED", note: string | null) {
    return prisma.$transaction(async (tx) => {
        const registration = await lockRegistration(tx, id);
        if (!registration) return { kind: "registration-not-found" } as const;
        if (registration.status === decision) return { kind: "ok", registration } as const;
        if (registration.status !== "PENDING") return { kind: "not-pending", status: registration.status } as const;
        if (decision === "APPROVED" && registration.vehicle.vehicle_type !== "CAR") {
            return { kind: "car-only" } as const;
        }

        const updated = await tx.parking_registration.update({
            where: { registration_id: id },
            data: { status: decision, reviewed_by_account_id: actor, reviewed_at: new Date(), review_note: note },
            select: registrationSelect,
        });
        return { kind: "ok", registration: updated } as const;
    });
}

type PassInput = { registrationId: bigint; validFrom: Date; validUntil: Date; passNumber: string };

function isAllowedMonth(validFrom: Date, requestedStartDate: Date) {
    return validFrom >= vietnamMonthStart(requestedStartDate);
}

export function issuePass(input: PassInput) {
    return prisma.$transaction(async (tx) => {
        const registration = await lockRegistration(tx, input.registrationId);
        if (!registration) return { kind: "registration-not-found" } as const;
        if (registration.status !== "APPROVED") return { kind: "not-approved", status: registration.status } as const;
        if (registration.vehicle.vehicle_type !== "CAR") return { kind: "car-only" } as const;
        if (!isAllowedMonth(input.validFrom, registration.requested_start_date)) {
            return { kind: "before-start-month" } as const;
        }

        // The generated number also identifies the period of older passes stored with a timezone offset.
        const existing = registration.monthly_pass.some((p) =>
            p.pass_number === input.passNumber || p.valid_from.getTime() === input.validFrom.getTime()
        );
        if (existing) return { kind: "ok", registration, isNew: false } as const;

        // Serialize new passes with invoice issuance for this apartment.
        await lockApartmentsForOwnership(tx, [registration.apartment.apartment_id]);
        await tx.monthly_pass.create({
            data: {
                registration_id: input.registrationId,
                pass_number: input.passNumber,
                valid_from: input.validFrom,
                valid_until: input.validUntil,
            },
        });
        const updated = await tx.parking_registration.findUniqueOrThrow({
            where: { registration_id: input.registrationId },
            select: registrationSelect,
        });
        return { kind: "ok", registration: updated, isNew: true } as const;
    });
}

// ---------- Khu đỗ và chỗ trống ----------

const areaCounts = {
    select: {
        parking_session: { where: { exit_time: null } },
        parking_space: { where: { allowed_vehicle_type: "CAR", retired_at: null, operational_status: "OUT_OF_SERVICE" } },
    },
} as const;

function availablePlaces(capacity: number, counts: { parking_session: number; parking_space: number }) {
    // Reserve a usable place for every open visit, including cars in bays that later become unusable.
    return Math.max(capacity - counts.parking_space - counts.parking_session, 0);
}

export async function listAreas() {
    const areas = await prisma.parking_area.findMany({
        where: { allowed_vehicle_type: "CAR" },
        orderBy: { area_code: "asc" },
        select: {
            parking_area_id: true,
            area_code: true,
            area_name: true,
            floor_label: true,
            capacity: true,
            status: true,
            allowed_vehicle_type: true,
            _count: areaCounts,
        },
    });
    return areas.map(({ _count, ...area }) => ({
        ...area,
        occupied: _count.parking_session,
        available: area.status === "ACTIVE" ? availablePlaces(area.capacity, _count) : 0,
    }));
}

export async function listAreaSpaces(areaId: bigint) {
    const rows = await prisma.$queryRaw<({
        space_code: string;
        allowed_vehicle_type: string;
        operational_status: string;
        occupancy_status: string;
        map_x: Prisma.Decimal;
        map_y: Prisma.Decimal;
    } | { space_code: null })[]>`
        SELECT s.space_code, s.allowed_vehicle_type, s.operational_status, s.occupancy_status, s.map_x, s.map_y
        FROM blue_moon.parking_area a
        LEFT JOIN blue_moon.parking_space_status s ON s.parking_area_id = a.parking_area_id
        WHERE a.parking_area_id = ${areaId}
        ORDER BY s.space_code
    `;
    if (rows.length === 0) return null;
    return rows.filter((row) => row.space_code !== null);
}

// ---------- Xe vào, xe ra ----------

const sessionSelect = {
    parking_session_id: true,
    entry_time: true,
    exit_time: true,
    parking_fee: true,
    collected_amount: true,
    collection_method: true,
    receipt_number: true,
    vehicle: { select: { license_plate: true, vehicle_type: true } },
    parking_area: { select: { parking_area_id: true, area_code: true } },
    ticket_type: { select: { ticket_code: true, ticket_name: true } },
    monthly_pass: { select: { pass_number: true, valid_until: true } },
    parking_space_usage: { select: { parking_space: { select: { space_code: true } } } },
} as const;

export type SessionRow = Prisma.parking_sessionGetPayload<{ select: typeof sessionSelect }>;

async function findValidPass(tx: Tx, vehicleId: bigint, at: Date) {
    const active = await tx.monthly_pass.findMany({
        where: {
            administrative_status: "ACTIVE",
            valid_from: { lte: at },
            valid_until: { gt: at },
            parking_registration: { vehicle_id: vehicleId, status: "APPROVED" },
        },
        orderBy: { valid_from: "desc" },
        select: {
            monthly_pass_id: true,
            pass_number: true,
            valid_from: true,
            parking_registration: { select: { requested_start_date: true } },
        },
    });
    return active.find((pass) => {
        const start = monthlyPassPeriodStart(pass.pass_number, pass.valid_from);
        return start <= at && isAllowedMonth(start, pass.parking_registration.requested_start_date);
    });
}

type CheckInInput = { plate: string; vehicleType: "CAR" | null; areaId: bigint; spaceCode: string | null; actor: bigint };

export async function checkIn(input: CheckInInput) {
    try {
        return await prisma.$transaction(async (tx) => {
            // Locking the area makes check-ins into it wait for each other,
            // so two cars cannot both take the last place.
            const areas = await tx.$queryRaw<{ capacity: number; status: string; allowed_vehicle_type: string }[]>`
                SELECT capacity, status, allowed_vehicle_type FROM blue_moon.parking_area
                WHERE parking_area_id = ${input.areaId} FOR UPDATE
            `;
            const area = areas[0];
            if (!area) return { kind: "area-not-found" } as const;
            if (area.status !== "ACTIVE") return { kind: "area-closed" } as const;
            if (area.allowed_vehicle_type !== "CAR") return { kind: "wrong-area" } as const;

            let vehicle = await tx.vehicle.findUnique({ where: { license_plate: input.plate } });
            if (vehicle && vehicle.vehicle_type !== "CAR") return { kind: "vehicle-type-mismatch" } as const;
            if (!vehicle && !input.vehicleType) return { kind: "vehicle-type-required" } as const;
            if (vehicle) {
                const open = await tx.parking_session.findFirst({
                    where: { vehicle_id: vehicle.vehicle_id, exit_time: null },
                    select: { parking_session_id: true },
                });
                if (open) return { kind: "already-inside", sessionId: open.parking_session_id } as const;
            }

            const { _count } = await tx.parking_area.findUniqueOrThrow({
                where: { parking_area_id: input.areaId },
                select: { _count: areaCounts },
            });
            if (availablePlaces(area.capacity, _count) === 0) return { kind: "area-full" } as const;

            let spaceId: bigint | null = null;
            if (input.spaceCode) {
                const space = await tx.parking_space.findFirst({
                    where: {
                        parking_area_id: input.areaId, space_code: input.spaceCode,
                        allowed_vehicle_type: "CAR", operational_status: "AVAILABLE", retired_at: null,
                    },
                    select: { parking_space_id: true },
                });
                if (!space) return { kind: "space-unavailable" } as const;
                const usage = await tx.parking_space_usage.findFirst({
                    where: { parking_space_id: space.parking_space_id, released_at: null },
                    select: { usage_id: true },
                });
                if (usage) return { kind: "space-unavailable" } as const;
                spaceId = space.parking_space_id;
            }

            if (!vehicle) {
                vehicle = await tx.vehicle.create({ data: { license_plate: input.plate, vehicle_type: "CAR" } });
            }
            const now = new Date();
            const pass = await findValidPass(tx, vehicle.vehicle_id, now);
            const ticket = await tx.ticket_type.findFirstOrThrow({
                where: { ticket_code: pass ? "MONTHLY" : "TRIP_CAR" },
            });

            const session = await tx.parking_session.create({
                data: {
                    vehicle_id: vehicle.vehicle_id,
                    parking_area_id: input.areaId,
                    ticket_type_id: ticket.ticket_type_id,
                    monthly_pass_id: pass?.monthly_pass_id ?? null,
                    checked_in_by_account_id: input.actor,
                    entry_time: now,
                },
                select: { parking_session_id: true },
            });
            if (spaceId) {
                // uq_space_open_usage refuses a space another car still occupies.
                await tx.parking_space_usage.create({
                    data: { parking_session_id: session.parking_session_id, parking_space_id: spaceId, occupied_from: now },
                });
            }
            const created = await tx.parking_session.findUniqueOrThrow({
                where: { parking_session_id: session.parking_session_id },
                select: sessionSelect,
            });
            return { kind: "created", session: created } as const;
        });
    } catch (error) {
        // Same vehicle entering two areas at once, or a space taken meanwhile.
        if (isUniqueConflict(error)) {
            const target = JSON.stringify((error as Prisma.PrismaClientKnownRequestError).meta ?? {});
            return target.includes("parking_space") ? { kind: "space-unavailable" } as const : { kind: "already-inside", sessionId: null } as const;
        }
        throw error;
    }
}

export function checkOut(sessionId: bigint, actor: bigint) {
    return prisma.$transaction(async (tx) => {
        const rows = await tx.$queryRaw<{ exit_time: Date | null }[]>`
            SELECT exit_time FROM blue_moon.parking_session WHERE parking_session_id = ${sessionId} FOR UPDATE
        `;
        if (rows.length === 0) return { kind: "session-not-found" } as const;

        // Already out: return the first result, never charge again.
        if (rows[0].exit_time === null) {
            const session = await tx.parking_session.findUniqueOrThrow({
                where: { parking_session_id: sessionId },
                select: { vehicle_id: true, monthly_pass_id: true, vehicle: { select: { vehicle_type: true } } },
            });
            const now = new Date();
            // A monthly pass must still be valid at exit; otherwise the trip is charged.
            const passStillValid = session.monthly_pass_id !== null &&
                (await findValidPass(tx, session.vehicle_id, now)) !== undefined;
            const trip = passStillValid ? null : await tx.ticket_type.findFirstOrThrow({
                where: { ticket_code: `TRIP_${session.vehicle.vehicle_type}` },
            });
            const fee = trip?.trip_fee ?? new Prisma.Decimal(0);
            const charged = fee.greaterThan(0);

            await tx.parking_session.update({
                where: { parking_session_id: sessionId },
                data: {
                    exit_time: now,
                    checked_out_by_account_id: actor,
                    parking_fee: fee,
                    collected_amount: fee,
                    collection_method: charged ? "CASH" : null,
                    collected_at: charged ? now : null,
                    receipt_number: charged ? `PX-${sessionId.toString().padStart(6, "0")}` : null,
                },
            });
            await tx.parking_space_usage.updateMany({
                where: { parking_session_id: sessionId, released_at: null },
                data: { released_at: now },
            });
        }
        const updated = await tx.parking_session.findUniqueOrThrow({ where: { parking_session_id: sessionId }, select: sessionSelect });
        return { kind: "ok", session: updated } as const;
    });
}

export function listSessions(filters: { open: boolean | null; areaId: bigint | null; plate: string | null }) {
    // A checkout updates an existing session, so the session ID only reflects the entry order.
    return prisma.$transaction(async (tx) => {
        const ids = await tx.$queryRaw<{ parking_session_id: bigint }[]>`
            SELECT s.parking_session_id
            FROM blue_moon.parking_session s
            JOIN blue_moon.vehicle v ON v.vehicle_id = s.vehicle_id
            WHERE (${filters.open}::boolean IS NULL OR (s.exit_time IS NULL) = ${filters.open}::boolean)
              AND (${filters.areaId}::bigint IS NULL OR s.parking_area_id = ${filters.areaId}::bigint)
              AND (${filters.plate}::text IS NULL OR v.license_plate = ${filters.plate}::text)
            ORDER BY COALESCE(s.exit_time, s.entry_time) DESC, s.parking_session_id DESC
            LIMIT ${filters.open === true ? null : 200}
        `;
        const sessions = await tx.parking_session.findMany({
            where: { parking_session_id: { in: ids.map(({ parking_session_id }) => parking_session_id) } },
            select: sessionSelect,
        });
        const byId = new Map(sessions.map((session) => [session.parking_session_id, session]));
        return ids.map(({ parking_session_id }) => byId.get(parking_session_id)!);
    }, { isolationLevel: "RepeatableRead" });
}
