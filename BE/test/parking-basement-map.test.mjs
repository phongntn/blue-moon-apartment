import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { test } from "node:test";
import { startHarness } from "./harness.mjs";

test("car parking maps all 231 spaces and tracks visits at active and retired spaces", async (t) => {
    const app = await startHarness();
    t.after(app.close);
    const { accessToken: token } = await app.signIn();
    const { accessToken: homeownerToken } = await app.signIn("hung");
    const mapPath = "/operation-map/basements";
    await app.expectError(403, "FORBIDDEN", "GET", mapPath, { token: homeownerToken });

    const map = () => app.ok(200, "GET", mapPath, { token });
    const basements = await map();
    assert.deepEqual(basements.map(({ floor }) => floor), ["B1", "B2", "B3"]);
    assert.deepEqual(basements.map(({ capacity }) => capacity), [78, 78, 75]);
    for (const { capacity, spaces } of basements) {
        assert.deepEqual(spaces.map(({ code }) => code).sort(),
            Array.from({ length: capacity }, (_, i) => `C${String(i + 1).padStart(2, "0")}`));
        assert.equal(new Set(spaces.map(({ x, y }) => `${x},${y}`)).size, capacity);
    }
    assert.deepEqual(basements[0].spaces.find(({ code }) => code === "C01"), {
        code: "C01", x: 5.844, y: 76.084, status: "UNRECORDED", licensePlate: null,
    });
    assert.equal(basements[2].spaces.find(({ code }) => code === "C42").y, 407.273);

    const areas = await app.ok(200, "GET", "/parking-areas", { token });
    assert(areas.every(({ vehicleType }) => vehicleType === "CAR"));
    const { id: areaId, capacity } = areas.find(({ code }) => code === "B2-CAR");
    assert.equal(capacity, 78);
    const retiredKey = { parking_area_id: BigInt(areaId), space_code: "C128" };
    const retiredSpace = await app.prisma.parking_space.upsert({
        where: { parking_area_id_space_code: retiredKey },
        update: { retired_at: new Date() },
        create: {
            ...retiredKey, allowed_vehicle_type: "CAR",
            map_x: 757, map_y: 588, retired_at: new Date(),
        },
    });
    const plate = () => `T${randomBytes(5).toString("hex").toUpperCase()}`;
    const licensePlate = plate();
    const entry = "/parking-sessions/check-in";
    await app.expectError(400, "INVALID_INPUT", "POST", entry, {
        token, body: { areaId, licensePlate, vehicleType: "MOTORBIKE" },
    });
    await app.expectError(400, "INVALID_INPUT", "POST", "/parking-registrations", {
        token: homeownerToken,
        body: { apartmentId: "1", licensePlate, vehicleType: "MOTORBIKE", requestedStartDate: "2099-01-01" },
    });
    await app.expectError(409, "SPACE_UNAVAILABLE", "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR", spaceCode: "C128" },
    });

    const assigned = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate, vehicleType: "CAR", spaceCode: "C78" },
    });
    await app.expectError(409, "SPACE_UNAVAILABLE", "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR", spaceCode: "C78" },
    });
    const unassigned = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR" },
    });
    const parkedOnRetiredSpace = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR" },
    });
    await app.prisma.parking_space_usage.create({
        data: { parking_session_id: BigInt(parkedOnRetiredSpace.id), parking_space_id: retiredSpace.parking_space_id },
    });
    const b2 = (await map()).find(({ floor }) => floor === "B2");
    assert.equal(b2.occupied, 3);
    assert.equal(b2.unassigned, 1);
    assert.deepEqual(b2.spaces.find(({ code }) => code === "C78"), {
        code: "C78", x: 736.364, y: 344.615, status: "OCCUPIED", licensePlate,
    });

    for (const { id } of [assigned, unassigned, parkedOnRetiredSpace]) {
        await app.ok(200, "POST", `/parking-sessions/${id}/check-out`, { token });
    }
    const cleared = (await map()).find(({ floor }) => floor === "B2");
    assert.equal(cleared.occupied, 0);
    assert.equal(cleared.unassigned, 0);
    assert.equal(cleared.spaces.find(({ code }) => code === "C78").status, "UNRECORDED");
});
