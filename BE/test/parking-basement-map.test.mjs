import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { test } from "node:test";
import { startHarness } from "./harness.mjs";

test("car parking maps all 231 spaces and tracks visits at active and retired spaces", async (t) => {
    const app = await startHarness();
    t.after(app.close);
    const { accessToken: token, user: admin } = await app.signIn();
    const { accessToken: homeownerToken } = await app.signIn("hung");
    const mapPath = "/operation-map/basements";
    await app.expectError(403, "FORBIDDEN", "GET", mapPath, { token: homeownerToken });

    const map = () => app.ok(200, "GET", mapPath, { token });
    const basements = await map();
    assert.deepEqual(basements.map(({ floor }) => floor), ["B1", "B2", "B3"]);
    assert.deepEqual(basements.map(({ capacity }) => capacity), [78, 78, 75]);
    assert.deepEqual(basements.map(({ occupied }) => occupied), [39, 39, 37]);
    for (const { capacity, occupied, unassigned, spaces } of basements) {
        assert.deepEqual(spaces.map(({ code }) => code).sort(),
            Array.from({ length: capacity }, (_, i) => `C${String(i + 1).padStart(2, "0")}`));
        assert.equal(new Set(spaces.map(({ x, y }) => `${x},${y}`)).size, capacity);
        assert.equal(spaces.filter(({ status }) => status === "OCCUPIED").length, occupied);
        assert.equal(unassigned, 0);
    }
    assert.deepEqual(basements[0].spaces.find(({ code }) => code === "C01"), {
        code: "C01", x: 5.844, y: 76.084, status: "UNRECORDED", licensePlate: null, session: null,
    });
    assert.equal(basements[2].spaces.find(({ code }) => code === "C42").y, 407.273);
    const monthlySpace = basements.flatMap(({ spaces }) => spaces).find(({ session }) => session?.ticket.code === "MONTHLY");
    assert.ok(monthlySpace.session.monthlyPass.passNumber);
    assert.ok(monthlySpace.session.registration.apartmentNumber);
    assert.ok(monthlySpace.session.registration.registeredBy);
    assert.ok(Date.parse(monthlySpace.session.monthlyPass.validUntil) > Date.parse(monthlySpace.session.monthlyPass.validFrom));
    const tripSpace = basements.flatMap(({ spaces }) => spaces).find(({ session }) => session?.ticket.code === "TRIP_CAR");
    assert.equal(tripSpace.session.monthlyPass, null);
    assert.equal(tripSpace.session.registration, null);

    const areas = await app.ok(200, "GET", "/parking-areas", { token });
    assert(areas.every(({ vehicleType }) => vehicleType === "CAR"));
    const { id: areaId, capacity } = areas.find(({ code }) => code === "B2-CAR");
    assert.equal(capacity, 78);
    const initialB2 = basements.find(({ floor }) => floor === "B2");
    const initialSpace = initialB2.spaces.find(({ code }) => code === "C77");
    assert.equal(initialSpace.status, "UNRECORDED");
    const finalSpace = initialB2.spaces.find(({ code }) => code === "C78");
    assert.deepEqual([finalSpace.x, finalSpace.y], [736.364, 344.615]);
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

    await app.prisma.vehicle.create({
        data: { license_plate: licensePlate, vehicle_type: "CAR", brand: "Toyota", color: "Trắng" },
    });
    const assigned = await app.ok(201, "POST", entry, {
        token, body: { areaId, licensePlate, vehicleType: "CAR", spaceCode: initialSpace.code },
    });
    await app.expectError(409, "SPACE_UNAVAILABLE", "POST", entry, {
        token, body: { areaId, licensePlate: plate(), vehicleType: "CAR", spaceCode: initialSpace.code },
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
    assert.equal(b2.occupied, initialB2.occupied + 3);
    assert.equal(b2.unassigned, 1);
    assert.deepEqual(b2.spaces.find(({ code }) => code === initialSpace.code), {
        ...initialSpace, status: "OCCUPIED", licensePlate,
        session: {
            id: assigned.id, vehicleType: "CAR", brand: "Toyota", color: "Trắng",
            ticket: assigned.ticket, entryTime: assigned.entryTime, checkedInBy: admin.displayName,
            registration: null, monthlyPass: null,
        },
    });

    for (const { id } of [assigned, unassigned, parkedOnRetiredSpace]) {
        await app.ok(200, "POST", `/parking-sessions/${id}/check-out`, { token });
    }
    const cleared = (await map()).find(({ floor }) => floor === "B2");
    assert.equal(cleared.occupied, initialB2.occupied);
    assert.equal(cleared.unassigned, 0);
    assert.deepEqual(cleared.spaces.find(({ code }) => code === initialSpace.code), initialSpace);
});
