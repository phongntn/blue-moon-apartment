import { prisma } from "../db.ts";
import { Prisma } from "../generated/prisma/client.ts";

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
