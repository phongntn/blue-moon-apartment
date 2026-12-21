import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

const basementAreaCodes = ["B1-CAR", "B2-CAR", "B3-CAR"];
const registrationDetailsSelect = {
    apartment: { select: { apartment_number: true } },
    user_account_parking_registration_submitted_by_account_idTouser_account: { select: { display_name: true } },
} as const;

export async function readOperationMapBasements() {
    const [areas, usages] = await prisma.$transaction([
        prisma.parking_area.findMany({
            where: { area_code: { in: basementAreaCodes }, allowed_vehicle_type: "CAR" },
            orderBy: { floor_label: "asc" },
            select: {
                parking_area_id: true, floor_label: true, capacity: true, status: true,
                _count: { select: { parking_session: { where: { exit_time: null, vehicle: { vehicle_type: "CAR" } } } } },
                parking_space: {
                    where: { allowed_vehicle_type: "CAR" },
                    orderBy: [{ map_y: "asc" }, { map_x: "asc" }],
                    select: { parking_space_id: true, space_code: true, map_x: true, map_y: true, operational_status: true, retired_at: true },
                },
            },
        }),
        prisma.parking_space_usage.findMany({
            where: {
                released_at: null,
                parking_session: {
                    exit_time: null,
                    parking_area: { area_code: { in: basementAreaCodes } },
                    vehicle: { vehicle_type: "CAR" },
                },
            },
            select: {
                parking_space_id: true,
                parking_session: {
                    select: {
                        parking_session_id: true,
                        parking_area_id: true,
                        entry_time: true,
                        ticket_type: { select: { ticket_code: true, ticket_name: true } },
                        vehicle: {
                            select: {
                                license_plate: true,
                                vehicle_type: true,
                                brand: true,
                                color: true,
                                parking_registration: {
                                    where: { status: "APPROVED" },
                                    orderBy: { registration_id: "desc" },
                                    take: 1,
                                    select: registrationDetailsSelect,
                                },
                            },
                        },
                        monthly_pass: {
                            select: {
                                pass_number: true,
                                valid_from: true,
                                valid_until: true,
                                administrative_status: true,
                                parking_registration: { select: registrationDetailsSelect },
                            },
                        },
                        user_account_parking_session_checked_in_by_account_idTouser_account: { select: { display_name: true } },
                    },
                },
            },
        }),
    ], { isolationLevel: "RepeatableRead" });

    const usageBySpace = new Map(usages.map(usage => [usage.parking_space_id, usage.parking_session]));
    return areas.map(area => {
        let assigned = 0;
        const spaces = area.parking_space.flatMap(space => {
            const usage = usageBySpace.get(space.parking_space_id);
            const session = usage?.parking_area_id === area.parking_area_id ? usage : null;
            if (session) assigned++;
            if (space.retired_at !== null) return [];
            const available = area.status === "ACTIVE" && space.operational_status === "AVAILABLE";
            const pass = session?.monthly_pass;
            const registration = pass?.parking_registration ?? session?.vehicle.parking_registration[0];
            return [{
                code: space.space_code,
                x: space.map_x.toNumber(),
                y: space.map_y.toNumber(),
                status: session ? "OCCUPIED" : available ? "UNRECORDED" : "OUT_OF_SERVICE",
                licensePlate: session?.vehicle.license_plate ?? null,
                session: session ? {
                    id: session.parking_session_id.toString(),
                    vehicleType: session.vehicle.vehicle_type,
                    brand: session.vehicle.brand,
                    color: session.vehicle.color,
                    ticket: { code: session.ticket_type.ticket_code, name: session.ticket_type.ticket_name },
                    entryTime: session.entry_time.toISOString(),
                    checkedInBy: session.user_account_parking_session_checked_in_by_account_idTouser_account.display_name,
                    registration: registration ? {
                        apartmentNumber: registration.apartment.apartment_number,
                        registeredBy: registration.user_account_parking_registration_submitted_by_account_idTouser_account.display_name,
                    } : null,
                    monthlyPass: pass ? {
                        passNumber: pass.pass_number,
                        validFrom: pass.valid_from.toISOString(),
                        validUntil: pass.valid_until.toISOString(),
                        status: pass.administrative_status,
                    } : null,
                } : null,
            }];
        });
        const occupied = area._count.parking_session;
        return {
            floor: area.floor_label,
            capacity: area.capacity,
            status: area.status,
            occupied,
            unassigned: occupied - assigned,
            spaces,
        };
    });
}

function numberedSlots(count: number, prefix: string) {
    return Array.from({ length: count }, (_, index) => {
        const slot = index + 1;
        return { slot, code: `${prefix}${String(slot).padStart(2, "0")}` };
    });
}

export async function readOperationMapFloor(floor: number, now = new Date()) {
    const floorLabel = String(floor).padStart(2, "0");
    const apartmentSlots = numberedSlots(18, `A${floorLabel}`).map(({ slot, code }) => ({
        slot,
        code,
        legacyCode: `A${floor}${String(slot).padStart(2, "0")}`,
    }));
    const bellSlots = numberedSlots(4, `BC-${floorLabel}-`);
    const deviceSlots = new Map([
        ...numberedSlots(6, "ELV-").map(point => ({ ...point, type: "ELEVATOR" })),
        ...numberedSlots(5, `CAM-${floorLabel}-`).map(point => ({ ...point, type: "CAMERA" })),
        ...bellSlots.map(point => ({ ...point, type: "FIRE_SAFETY" })),
    ].map(point => [point.code, point]));
    const apartmentCodes = [...new Set(apartmentSlots.flatMap(({ code, legacyCode }) => [code, legacyCode]))];
    const apartmentWhere = { floor_number: floor, apartment_number: { in: apartmentCodes } };

    const [apartments, owners, facilities, fireEvents] = await prisma.$transaction([
        prisma.apartment.findMany({
            where: apartmentWhere,
            select: { apartment_id: true, apartment_number: true, floor_number: true, area: true },
            orderBy: { apartment_number: "asc" },
        }),
        prisma.ownership_assignment.findMany({
            where: {
                apartment: apartmentWhere,
                effective_from: { lte: now },
                OR: [{ effective_until: null }, { effective_until: { gt: now } }],
            },
            select: {
                apartment_id: true,
                user_account_ownership_assignment_homeowner_account_idTouser_account: {
                    select: { display_name: true },
                },
            },
        }),
        prisma.facility.findMany({
            where: { facility_code: { in: [...deviceSlots.keys()] } },
            select: {
                facility_code: true, facility_name: true, facility_type: true,
                current_status: true, location_description: true, installed_on: true,
                facility_status_history: {
                    select: { changed_at: true, note: true },
                    orderBy: { history_id: "desc" },
                    take: 1,
                },
            },
        }),
        prisma.fire_alert_event.findMany({
            where: {
                source_reference: { in: bellSlots.map(({ code }) => code) },
                detected_at: { lte: now },
                alert: { some: { alert_type: "FIRE", resolved_at: null } },
            },
            select: { source_reference: true, event_reference: true, detected_at: true, is_simulated: true },
            orderBy: [{ detected_at: "desc" }, { fire_event_id: "desc" }],
        }),
    ], { isolationLevel: "RepeatableRead" });

    const apartmentsByCode = new Map(apartments.map(row => [row.apartment_number, row]));
    const ownersByApartment = new Map(owners.map(row => [
        row.apartment_id,
        row.user_account_ownership_assignment_homeowner_account_idTouser_account.display_name,
    ]));
    const activeFire = new Map(fireEvents.reverse().map(event => [event.source_reference, event]));
    return {
        floorNumber: floor,
        apartments: apartmentSlots.flatMap(({ slot, code, legacyCode }) => {
            const row = apartmentsByCode.get(code) ?? apartmentsByCode.get(legacyCode);
            if (!row) return [];
            return [{
                slot,
                id: row.apartment_id.toString(),
                apartmentNumber: row.apartment_number,
                floorNumber: row.floor_number,
                area: row.area.toFixed(2),
                ownerName: ownersByApartment.get(row.apartment_id) ?? null,
            }];
        }),
        devices: facilities.flatMap(row => {
            const point = deviceSlots.get(row.facility_code);
            if (!point || point.type !== row.facility_type) return [];
            const event = activeFire.get(row.facility_code);
            const lastChange = row.facility_status_history[0];
            return [{
                slot: point.slot,
                code: row.facility_code,
                type: row.facility_type,
                name: row.facility_name,
                location: row.location_description,
                status: row.current_status,
                installedOn: row.installed_on?.toISOString().slice(0, 10) ?? null,
                statusChangedAt: lastChange?.changed_at.toISOString() ?? null,
                statusNote: lastChange?.note ?? null,
                fireEvent: event ? {
                    reference: event.event_reference,
                    detectedAt: event.detected_at.toISOString(),
                    simulated: event.is_simulated,
                } : null,
            }];
        }),
    };
}

// Demo inventory. Apartment and facility codes must match the FE asset exactly.
const placementByFacility = {
    "ELV-01": "1",
    "ELV-02": "1",
    "GEN-01": "B1",
    "PUMP-01": "B1",
    "FIRE-01": "BUILDING",
    "DEMO-FIRE-101": "1",
} as const;

export function loadOperationMap(floor: string, floorNumber: number) {
    return prisma.$transaction(async (tx) => {
        const at = new Date();
        const apartments = await tx.$queryRaw<{
            id: string;
            apartmentNumber: string;
            currentOwner: { id: string; displayName: string } | null;
        }[]>`
            SELECT a.apartment_id::text AS id, a.apartment_number AS "apartmentNumber",
                   current_owner.profile AS "currentOwner"
            FROM blue_moon.apartment a
            LEFT JOIN LATERAL (
                SELECT jsonb_build_object('id', u.account_id::text, 'displayName', u.display_name) AS profile
                FROM blue_moon.ownership_assignment o
                JOIN blue_moon.user_account u ON u.account_id = o.homeowner_account_id
                WHERE o.apartment_id = a.apartment_id AND o.effective_from <= ${at}
                  AND (o.effective_until IS NULL OR ${at} < o.effective_until)
                ORDER BY o.effective_from DESC, o.assignment_id DESC
                LIMIT 1
            ) current_owner ON true
            WHERE a.floor_number = ${floorNumber}
            ORDER BY a.apartment_number
        `;
        const floorCodes: string[] = Object.entries(placementByFacility)
            .filter(([, placement]) => placement === floor)
            .map(([code]) => code);
        const buildingCodes = Object.entries(placementByFacility)
            .filter(([, placement]) => placement === "BUILDING")
            .map(([code]) => code);

        const devices = await tx.facility.findMany({
            where: { facility_code: { in: [...floorCodes, ...buildingCodes] } },
            orderBy: { facility_code: "asc" },
            select: {
                facility_code: true, facility_name: true, current_status: true,
                facility_status_history: {
                    orderBy: [{ changed_at: "desc" }, { history_id: "desc" }],
                    take: 1,
                    select: { history_id: true, new_status: true, changed_at: true },
                },
            },
        });

        if (apartments.length === 0 && !devices.some((device) => floorCodes.includes(device.facility_code))) {
            return { floor, apartments: [], facilities: [], fireAlerts: [] };
        }

        const fires = await tx.alert.findMany({
            where: {
                alert_type: "FIRE", resolved_at: null,
                fire_alert_event: { source_reference: { in: devices.map((device) => device.facility_code) } },
            },
            orderBy: [{ triggered_at: "desc" }, { alert_id: "desc" }],
            select: {
                alert_id: true, title: true, severity: true,
                fire_alert_event: {
                    select: { event_reference: true, source_reference: true, detected_at: true, is_simulated: true },
                },
            },
        });

        return {
            floor,
            apartments,
            facilities: devices.map((device) => {
                const [latest] = device.facility_status_history;
                return {
                    facilityCode: device.facility_code,
                    name: device.facility_name,
                    scope: floorCodes.includes(device.facility_code) ? "FLOOR" : "BUILDING",
                    currentStatus: device.current_status,
                    latestStatusChange: latest ? {
                        id: latest.history_id.toString(), status: latest.new_status, changedAt: latest.changed_at,
                    } : null,
                };
            }),
            fireAlerts: fires.flatMap(({ alert_id, title, severity, fire_alert_event: event }) => event ? [{
                id: alert_id.toString(), title, severity, eventReference: event.event_reference,
                facilityCode: event.source_reference, detectedAt: event.detected_at, isSimulated: event.is_simulated,
            }] : []),
        };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead });
}
