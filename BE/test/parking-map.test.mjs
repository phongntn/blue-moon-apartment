import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { test } from "node:test";
import { startHarness } from "./harness.mjs";

test("car parking maps all 384 spaces and tracks assigned and unassigned visits", async (t) => {
    const app = await startHarness();
    t.after(app.close);
    const { accessToken: token } = await app.signIn();
    const { accessToken: homeownerToken } = await app.signIn("hung");
    const mapPath = "/operation-map/basements";
    await app.expectError(403, "FORBIDDEN", "GET", mapPath, { token: homeownerToken });

    const map = () => app.ok(200, "GET", mapPath, { token });
    const basements = await map();
    assert.deepEqual(basements.map(({ floor }) => floor), ["B1", "B2", "B3"]);
    assert.equal(basements.reduce((total, basement) => total + basement.capacity, 0), 384);
    for (const { capacity, spaces } of basements) {
        assert.equal(capacity, 128);
        assert.equal(spaces.length, capacity);
        assert.equal(new Set(spaces.map(({ x, y }) => `${x},${y}`)).size, capacity);
        assert.equal(new Set(spaces.map(({ code }) => code)).size, capacity);
    }

    const areas = await app.ok(200, "GET", "/parking-areas", { token });
    assert(areas.every(({ vehicleType }) => vehicleType === "CAR"));
    const { id: areaId } = areas.find(({ code }) => code === "B2-CAR");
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

    const assigned = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate, vehicleType: "CAR", spaceCode: "C128" },
    });
    await app.expectError(409, "SPACE_UNAVAILABLE", "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR", spaceCode: "C128" },
    });
    const unassigned = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR" },
    });
    const b2 = (await map()).find(({ floor }) => floor === "B2");
    assert.equal(b2.occupied, 2);
    assert.equal(b2.unassigned, 1);
    assert.deepEqual(b2.spaces.find(({ code }) => code === "C128"), {
        code: "C128", x: 757, y: 588, status: "OCCUPIED", licensePlate,
    });

    for (const { id } of [assigned, unassigned]) {
        await app.ok(200, "POST", `/parking-sessions/${id}/check-out`, { token });
    }
    const cleared = (await map()).find(({ floor }) => floor === "B2");
    assert.equal(cleared.occupied, 0);
    assert.equal(cleared.unassigned, 0);
    assert.equal(cleared.spaces.find(({ code }) => code === "C128").status, "UNRECORDED");
});
