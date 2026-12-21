import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { after, before, describe, test } from "node:test";
import { Client } from "pg";
import { getTestDatabaseUrl } from "./database-url.mjs";
import { startHarness } from "./harness.mjs";

describe("P1 floor operation map", () => {
    let app;
    let admin;
    let owner;
    let previousOwner;
    let apartment;
    let unowned;
    const floor = (code) => `/operation-map/floors/${code}`;

    before(async () => {
        const client = new Client({ connectionString: getTestDatabaseUrl() });
        await client.connect();
        try {
            const sql = await readFile(new URL("../database/local-db/fixtures/p1-operation-map.sql", import.meta.url), "utf8");
            await client.query(sql);
            await client.query(sql);
        } finally {
            await client.end();
        }
        app = await startHarness();
        admin = await app.signIn();
        owner = await app.signIn("hung");
        previousOwner = await app.signIn("lan");
        apartment = await app.createApartment();
        unowned = await app.createApartment();
        const [start, middle] = [new Date("2000-01-01T00:00:00Z"), new Date("2001-01-01T00:00:00Z")];
        await app.prisma.ownership_assignment.createMany({
            data: [
                { homeowner_account_id: BigInt(previousOwner.user.id), effective_from: start, effective_until: middle },
                { homeowner_account_id: BigInt(owner.user.id), effective_from: middle, effective_until: new Date("2099-01-01T00:00:00Z") },
                { homeowner_account_id: BigInt(previousOwner.user.id), effective_from: new Date("2099-01-01T00:00:00Z") },
            ].map((row) => ({ ...row, apartment_id: BigInt(apartment.id), created_by_account_id: BigInt(admin.user.id) })),
        });
    });
    after(async () => { await app?.close(); });

    test("loads current owners, devices and only matching unresolved fire", async () => {
        const token = admin.accessToken;
        const data = await app.ok(200, "GET", floor("1"), { token });
        assert.equal(data.floor, "1");
        assert.equal(data.apartments.find((row) => row.id === apartment.id).currentOwner.id, owner.user.id);
        assert.equal(data.apartments.find((row) => row.id === unowned.id).currentOwner, null);
        const elevator = data.facilities.find((row) => row.facilityCode === "ELV-01");
        assert.equal(elevator.currentStatus, "OPERATIONAL");
        assert.ok(elevator.latestStatusChange.changedAt);
        assert.deepEqual(data.fireAlerts.map(({ eventReference, facilityCode, isSimulated }) =>
            [eventReference, facilityCode, isSimulated]), [["P1-SIM-OPEN", "DEMO-FIRE-101", true]]);
    });

    test("recognizes a basement, shows building devices and returns an empty valid floor", async () => {
        const token = admin.accessToken;
        const data = await app.ok(200, "GET", floor("B1"), { token });
        assert.deepEqual(data.apartments, []);
        assert.deepEqual(data.fireAlerts, []);
        assert.equal(data.facilities.find((row) => row.facilityCode === "FIRE-01").scope, "BUILDING");
        assert.equal(data.facilities.find((row) => row.facilityCode === "PUMP-01").scope, "FLOOR");
        assert.deepEqual(await app.ok(200, "GET", floor("9999"), { token }), {
            floor: "9999", apartments: [], facilities: [], fireAlerts: [],
        });
    });

    test("serves slot layouts alongside the existing floor API", async () => {
        const token = admin.accessToken;
        const path = `${floor("6")}/layout`;
        const layout = await app.ok(200, "GET", path, { token });
        assert.equal(layout.floorNumber, 6);
        assert.equal(layout.apartments.length, 18);
        assert.equal(layout.apartments.filter(({ ownerName }) => ownerName !== null).length, 6);
        assert.equal(layout.apartments.find(({ apartmentNumber }) => apartmentNumber === "A0601").ownerName, "Nguyễn Minh Hùng");
        assert.equal(layout.apartments.find(({ apartmentNumber }) => apartmentNumber === "A0603").ownerName, null);
        assert.equal(layout.devices.length, 15);
        assert.equal((await app.ok(200, "GET", floor("6"), { token })).floor, "6");
        await app.expectError(403, "FORBIDDEN", "GET", path, { token: owner.accessToken });
        await app.expectError(400, "INVALID_FLOOR", "GET", `${floor("1")}/layout`, { token });
    });

    test("chooses the latest device history by time and then by ID", async () => {
        const device = await app.prisma.facility.findUniqueOrThrow({ where: { facility_code: "DEMO-FIRE-101" } });
        const [{ at }] = await app.prisma.$queryRaw`
            SELECT GREATEST(now(), MAX(changed_at) + INTERVAL '1 second') AS at
            FROM blue_moon.facility_status_history
            WHERE facility_id = ${device.facility_id}
        `;
        const timestamp = new Date(at);
        const second = await app.prisma.$transaction(async (tx) => {
            const record = (previous_status, new_status) => tx.facility_status_history.create({
                data: {
                    facility_id: device.facility_id, recorded_by_account_id: BigInt(admin.user.id),
                    previous_status, new_status, changed_at: timestamp,
                },
            });
            await record(device.current_status, "MAINTENANCE");
            return record("MAINTENANCE", "OPERATIONAL");
        });
        const data = await app.ok(200, "GET", floor("1"), { token: admin.accessToken });
        const marker = data.facilities.find((row) => row.facilityCode === "DEMO-FIRE-101");
        assert.equal(marker.currentStatus, "OPERATIONAL");
        assert.equal(marker.latestStatusChange.id, second.history_id.toString());
        assert.equal(marker.latestStatusChange.status, "OPERATIONAL");
    });

    test("keeps authorization and validates canonical floor codes", async () => {
        await app.expectError(401, "UNAUTHORIZED", "GET", floor("1"));
        await app.expectError(403, "FORBIDDEN", "GET", floor("1"), { token: owner.accessToken });
        for (const code of ["-1", "B0", "01", "b1", "2147483648"]) {
            await app.expectError(400, "INVALID_INPUT", "GET", floor(code), { token: admin.accessToken });
        }
    });

    test("broadcasts active fire events to residents and lets only admins resolve them", async () => {
        const adminOptions = { token: admin.accessToken };
        const ownerOptions = { token: owner.accessToken };
        const activePath = "/fire-alerts/active";
        await app.expectError(401, "UNAUTHORIZED", "GET", activePath);
        const original = await app.ok(200, "GET", activePath, ownerOptions);
        assert.ok(original.some((event) => event.eventReference === "P1-SIM-OPEN"));
        assert.ok(original.every((event) => event.eventReference !== "P1-SIM-CLOSED"));
        await app.expectError(403, "FORBIDDEN", "POST", "/fire-alerts/simulate", {
            ...ownerOptions, body: { facilityCode: "BC-06-02" },
        });
        const created = await app.ok(201, "POST", "/fire-alerts/simulate", {
            ...adminOptions, body: { facilityCode: "BC-06-02" },
        });
        const adminList = await app.ok(200, "GET", activePath, adminOptions);
        const ownerList = await app.ok(200, "GET", activePath, ownerOptions);
        const alert = adminList.find(({ id }) => id === created.id);
        assert.equal(alert.sourceReference, "BC-06-02");
        assert.equal(alert.isSimulated, true);
        assert.equal(alert.severity, "CRITICAL");
        assert.deepEqual(ownerList.find(({ id }) => id === created.id), alert);
        const layout = await app.ok(200, "GET", `${floor("6")}/layout`, adminOptions);
        assert.equal(layout.devices.find(({ code }) => code === "BC-06-02").fireEvent.reference, alert.eventReference);

        const resolvePath = `/fire-alerts/${created.id}/resolve`;
        await app.expectError(403, "FORBIDDEN", "POST", resolvePath, ownerOptions);
        const resolved = await Promise.all([
            app.ok(200, "POST", resolvePath, adminOptions),
            app.ok(200, "POST", resolvePath, adminOptions),
        ]);
        assert.ok(resolved[0].resolvedAt);
        assert.deepEqual(resolved[0], resolved[1]);
        assert.ok((await app.ok(200, "GET", activePath, ownerOptions)).every(({ id }) => id !== created.id));
        const updatedLayout = await app.ok(200, "GET", `${floor("6")}/layout`, adminOptions);
        assert.equal(updatedLayout.devices.find(({ code }) => code === "BC-06-02").fireEvent, null);
    });
});
