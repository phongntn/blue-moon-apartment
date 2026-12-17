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

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        guard = await app.signIn("baove");
    });
    after(async () => { await app?.close(); });

    async function createArea() {
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Space map fixture", floor_label: "B1", capacity: 3 },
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
        const readMap = () => app.ok(200, "GET", mapPath(areaId), options(admin));
        const available = async () => (await app.ok(200, "GET", "/parking-areas", options(guard))).find((area) => area.id === areaId).available;
        const enter = (spaceCode) => app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId, spaceCode, vehicleType: "CAR", licensePlate: randomBytes(6).toString("hex").toUpperCase(),
        }));
        const exit = (session) => app.ok(200, "POST", `/parking-sessions/${session.id}/check-out`, options(guard));

        const initial = await readMap();
        assert.deepEqual(initial, ["P-01", "P-02", "P-03"].map((code) => ({
            code, vehicleType: "CAR", operationalStatus: code === "P-03" ? "OUT_OF_SERVICE" : "AVAILABLE",
            occupancyStatus: "UNRECORDED_OCCUPANCY", mapX: 12.125, mapY: 50.5,
        })));
        assert.equal(await available(), 3);
        const unassigned = await enter();
        assert.deepEqual(await readMap(), initial);
        assert.equal(await available(), 2);
        const assigned = await enter("P-01");
        assert.deepEqual(await readMap(), [{ ...initial[0], occupancyStatus: "OCCUPIED" }, ...initial.slice(1)]);
        assert.equal(await available(), 1);
        await exit(assigned);
        assert.deepEqual(await readMap(), initial);
        assert.equal(await available(), 2);
        await exit(unassigned);
        assert.equal(await available(), 3);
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
