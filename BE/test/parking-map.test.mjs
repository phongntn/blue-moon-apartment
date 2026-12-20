import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

describe("Parking space map", () => {
    let app;
    let admin;
    let guard;
    const options = (session, body) => ({ token: session.accessToken, body });
    const mapPath = (areaId) => `/parking-areas/${areaId}/spaces`;
    const plate = () => randomBytes(6).toString("hex").toUpperCase();
    const readArea = async (areaId) =>
        (await app.ok(200, "GET", "/parking-areas", options(guard))).find((area) => area.id === areaId);

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        guard = await app.signIn("baove");
    });
    after(async () => { await app?.close(); });

    async function createArea(capacity = 3) {
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Space map fixture", floor_label: "B1", capacity },
        });
        return area.parking_area_id.toString();
    }

    test("reports assigned occupancy separately from capacity before entry, inside and after exit", async () => {
        const areaId = await createArea();
        for (const [code, status] of [["P-01", "AVAILABLE"], ["P-02", "AVAILABLE"], ["P-03", "OUT_OF_SERVICE"]]) {
            await app.prisma.parking_space.create({ data: {
                parking_area_id: BigInt(areaId), space_code: code, allowed_vehicle_type: "CAR",
                operational_status: status, map_x: "12.125", map_y: "50.500",
            } });
        }
        await app.prisma.parking_space.create({ data: {
            parking_area_id: BigInt(areaId), space_code: "P-04", allowed_vehicle_type: "CAR",
            operational_status: "OUT_OF_SERVICE", retired_at: new Date(), map_x: "12.125", map_y: "50.500",
        } });
        const readMap = () => app.ok(200, "GET", mapPath(areaId), options(admin));
        const available = async () => (await readArea(areaId)).available;
        const enter = (spaceCode) => app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId, spaceCode, vehicleType: "CAR", licensePlate: plate(),
        }));
        const exit = (session) => app.ok(200, "POST", `/parking-sessions/${session.id}/check-out`, options(guard));

        const initial = await readMap();
        assert.deepEqual(initial, ["P-01", "P-02", "P-03"].map((code) => ({
            code, vehicleType: "CAR", operationalStatus: code === "P-03" ? "OUT_OF_SERVICE" : "AVAILABLE",
            occupancyStatus: "UNRECORDED_OCCUPANCY", mapX: 12.125, mapY: 50.5,
        })));
        assert.equal(await available(), 2);
        const unassigned = await enter();
        assert.deepEqual(await readMap(), initial);
        assert.equal(await available(), 1);
        const assigned = await enter("P-01");
        assert.deepEqual(await readMap(), [{ ...initial[0], occupancyStatus: "OCCUPIED" }, ...initial.slice(1)]);
        assert.equal(await available(), 0);
        await exit(unassigned);
        assert.equal(await available(), 1);
        await app.prisma.parking_space.update({
            where: { parking_area_id_space_code: { parking_area_id: BigInt(areaId), space_code: "P-01" } },
            data: { operational_status: "OUT_OF_SERVICE" },
        });
        const disabled = { ...initial[0], operationalStatus: "OUT_OF_SERVICE" };
        assert.deepEqual(await readMap(), [{ ...disabled, occupancyStatus: "OCCUPIED" }, ...initial.slice(1)]);
        assert.equal(await available(), 0);
        await exit(assigned);
        assert.deepEqual(await readMap(), [disabled, ...initial.slice(1)]);
        assert.equal(await available(), 1);
    });

    test("rejects the 78th unassigned car when one space is out of service", async () => {
        const areaId = await createArea(78);
        await app.prisma.parking_space.createMany({
            data: Array.from({ length: 78 }, (_, index) => ({
                parking_area_id: BigInt(areaId), space_code: `C${String(index + 1).padStart(2, "0")}`,
                allowed_vehicle_type: "CAR", operational_status: index === 77 ? "OUT_OF_SERVICE" : "AVAILABLE",
                map_x: index, map_y: 0,
            })),
        });
        const ticket = await app.prisma.ticket_type.findUniqueOrThrow({ where: { ticket_code: "TRIP_CAR" } });
        const vehicles = await app.prisma.vehicle.createManyAndReturn({
            data: Array.from({ length: 77 }, () => ({ license_plate: plate(), vehicle_type: "CAR" })),
            select: { vehicle_id: true },
        });
        await app.prisma.parking_session.createMany({
            data: vehicles.map(({ vehicle_id }) => ({
                vehicle_id, parking_area_id: BigInt(areaId), ticket_type_id: ticket.ticket_type_id,
                checked_in_by_account_id: BigInt(guard.user.id),
            })),
        });

        const { capacity, occupied, available } = await readArea(areaId);
        assert.deepEqual({ capacity, occupied, available }, { capacity: 78, occupied: 77, available: 0 });
        await app.expectError(409, "AREA_FULL", "POST", "/parking-sessions/check-in", options(guard, {
            areaId, vehicleType: "CAR", licensePlate: plate(),
        }));
    });

    test("retains capacity without assigned bays and reports zero availability when closed", async () => {
        const areaId = await createArea();
        assert.equal((await readArea(areaId)).available, 3);
        await app.prisma.parking_area.update({
            where: { parking_area_id: BigInt(areaId) },
            data: { status: "CLOSED" },
        });
        assert.equal((await readArea(areaId)).available, 0);
        await app.expectError(409, "AREA_CLOSED", "POST", "/parking-sessions/check-in", options(guard, {
            areaId, vehicleType: "CAR", licensePlate: plate(),
        }));
    });

    test("distinguishes an empty area from a missing area and restricts access", async () => {
        const areaId = await createArea();
        const path = mapPath(areaId);
        for (const session of [admin, guard]) assert.deepEqual(await app.ok(200, "GET", path, options(session)), []);
        const unauthenticated = await app.request("GET", path);
        assert.equal(unauthenticated.status, 401);
        for (const username of ["hung", "kythuat"]) {
            await app.expectError(403, "FORBIDDEN", "GET", path, options(await app.signIn(username)));
        }
        for (const missing of ["bogus", "9223372036854775807"]) {
            await app.expectError(404, "AREA_NOT_FOUND", "GET", mapPath(missing), options(admin));
        }
    });
});
