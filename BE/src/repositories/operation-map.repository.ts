import { prisma } from "../db.ts";

const basementAreaCodes = ["B1-CAR", "B2-CAR", "B3-CAR"];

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
                    select: { parking_space_id: true, space_code: true, map_x: true, map_y: true, operational_status: true },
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
                parking_session: { select: { parking_area_id: true, vehicle: { select: { license_plate: true } } } },
            },
        }),
    ], { isolationLevel: "RepeatableRead" });

    const usageBySpace = new Map(usages.map(usage => [usage.parking_space_id, usage.parking_session]));
    return areas.map(area => {
        const spaces = area.parking_space.map(space => {
            const session = usageBySpace.get(space.parking_space_id);
            const licensePlate = session?.parking_area_id === area.parking_area_id ? session.vehicle.license_plate : null;
            const available = area.status === "ACTIVE" && space.operational_status === "AVAILABLE";
            return {
                code: space.space_code,
                x: space.map_x.toNumber(),
                y: space.map_y.toNumber(),
                status: licensePlate ? "OCCUPIED" : available ? "UNRECORDED" : "OUT_OF_SERVICE",
                licensePlate,
            };
        });
        const occupied = area._count.parking_session;
        return {
            floor: area.floor_label,
            capacity: area.capacity,
            status: area.status,
            occupied,
            unassigned: occupied - spaces.filter(space => space.licensePlate !== null).length,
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
