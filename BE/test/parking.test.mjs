import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { businessDate, formatDateOnly, formatPeriod } from "../src/utils/inputs.ts";
import { startHarness } from "./harness.mjs";

describe("Parking registrations and monthly passes", () => {
    let app;
    let admin;
    let guard;
    let owner;
    let buyer;
    let areaId;
    const options = (session, body) => ({ token: session.accessToken, body });
    const path = "/parking-registrations";
    const passPath = (registration) => `${path}/${registration.id}/monthly-passes`;
    const plate = () => randomBytes(6).toString("hex").toUpperCase();

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        guard = await app.signIn("baove");
        const newOwner = async () => app.signIn((await app.createHomeowner(admin.accessToken)).username);
        [owner, buyer] = await Promise.all([newOwner(), newOwner()]);
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Parking fixture", floor_label: "B1", capacity: 2 },
        });
        areaId = area.parking_area_id.toString();
    });
    after(async () => { await app?.close(); });

    async function assignApartment() {
        const { id } = await app.createApartment();
        return app.ok(201, "POST", `/apartments/${id}/ownership-assignments`, options(admin, {
            homeownerAccountId: owner.user.id, reason: "Parking fixture",
        }));
    }

    function transfer(assignment) {
        return app.ok(201, "POST", `/apartments/${assignment.apartmentId}/ownership-transfers`, options(admin, {
            expectedAssignmentId: assignment.id, homeownerAccountId: buyer.user.id, reason: "Parking handover",
        }));
    }

    function registration(assignment, requestedStartDate = formatDateOnly(businessDate())) {
        return { apartmentId: assignment.apartmentId, licensePlate: plate(), vehicleType: "CAR", requestedStartDate };
    }

    async function approve(body) {
        const pending = await app.ok(201, "POST", path, options(owner, body));
        return app.ok(200, "POST", `${path}/${pending.id}/review`, options(admin, { decision: "APPROVED" }));
    }

    async function approveNextMonth() {
        const today = businessDate();
        const next = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() + 1, 1));
        const body = registration(await assignApartment(), formatDateOnly(next));
        return { approved: await approve(body), period: formatPeriod(today) };
    }

    async function assertTripTicket(approved) {
        const entry = await app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId, licensePlate: approved.vehicle.licensePlate,
        }));
        assert.equal(entry.ticket.code, "TRIP_CAR");
        assert.equal(entry.monthlyPass, null);
        await app.ok(200, "POST", `/parking-sessions/${entry.id}/check-out`, options(guard));
    }

    test("admin can initialize car profiles without overwriting existing details or creating visits", async () => {
        const licensePlate = plate();
        const stored = await app.prisma.vehicle.create({ data: {
            license_plate: licensePlate, vehicle_type: "CAR", brand: "Toyota",
        } });
        const body = { licensePlate, brand: "Ford", color: "Trắng" };
        await app.expectError(403, "FORBIDDEN", "POST", "/parking-vehicles", options(guard, body));
        await app.expectError(403, "FORBIDDEN", "POST", "/parking-vehicles", options(owner, body));
        const profile = await app.ok(200, "POST", "/parking-vehicles", options(admin, body));
        assert.deepEqual(profile, { licensePlate, vehicleType: "CAR", brand: "Toyota", color: "Trắng" });
        assert.deepEqual(await app.ok(200, "POST", "/parking-vehicles", options(admin, {
            ...body, brand: "Honda", color: "Đen",
        })), profile);
        const updated = await app.prisma.vehicle.findUniqueOrThrow({ where: { license_plate: licensePlate } });
        assert.equal(updated.vehicle_id, stored.vehicle_id);
        assert.equal(await app.prisma.parking_session.count({ where: { vehicle_id: stored.vehicle_id } }), 0);

        const newProfile = { licensePlate: plate(), brand: "VinFast", color: "Xanh dương" };
        assert.deepEqual(await app.ok(200, "POST", "/parking-vehicles", options(admin, newProfile)), {
            ...newProfile, vehicleType: "CAR",
        });
        const motorbike = await app.prisma.vehicle.create({ data: { license_plate: plate(), vehicle_type: "MOTORBIKE" } });
        await app.expectError(409, "VEHICLE_TYPE_MISMATCH", "POST", "/parking-vehicles", options(admin, {
            ...body, licensePlate: motorbike.license_plate,
        }));
    });

    test("transfer preserves the submitter's access and keeps the open session", async () => {
        const moved = await assignApartment();
        const kept = await assignApartment();
        const other = await app.ok(201, "POST", path, options(owner, registration(kept)));
        const body = registration(moved);
        const approved = await approve(body);
        const period = body.requestedStartDate.slice(0, 7);
        const issued = await app.ok(201, "POST", passPath(approved), options(admin, { period }));
        const entry = await app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId, licensePlate: body.licensePlate,
        }));
        assert.equal(entry.ticket.code, "MONTHLY");
        assert.equal(entry.monthlyPass.passNumber, issued.monthlyPasses[0].passNumber);
        assert.deepEqual(await app.ok(200, "GET", path, options(buyer)), []);

        await transfer(moved);
        const apartmentPath = `/apartments/${moved.apartmentId}`;
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", apartmentPath, options(owner));
        await app.ok(200, "GET", apartmentPath, options(buyer));
        const own = await app.ok(201, "POST", path, options(buyer, registration(moved)));
        assert.deepEqual(await app.ok(200, "GET", path, options(owner)), [issued, other]);
        assert.deepEqual(await app.ok(200, "GET", `${path}?status=APPROVED`, options(owner)), [issued]);
        assert.deepEqual(await app.ok(200, "GET", path, options(buyer)), [own]);
        assert.deepEqual(await app.ok(200, "GET", `${path}?status=APPROVED`, options(buyer)), []);
        const all = await app.ok(200, "GET", path, options(admin));
        for (const row of [issued, other, own]) assert.deepEqual(all.find(({ id }) => id === row.id), row);
        const stored = await app.prisma.parking_registration.findUniqueOrThrow({
            where: { registration_id: BigInt(issued.id) },
        });
        assert.equal(stored.submitted_by_account_id.toString(), owner.user.id);
        await app.expectError(403, "APARTMENT_NOT_OWNED", "POST", path, options(owner, registration(moved)));
        await app.expectError(409, "REGISTRATION_EXISTS", "POST", path, options(buyer, body));
        await app.expectError(403, "FORBIDDEN", "POST", passPath(issued), options(owner, { period }));
        const open = await app.ok(200, "GET", `/parking-sessions?open=true&areaId=${areaId}`, options(guard));
        assert.deepEqual(open, [entry]);
        const exit = await app.ok(200, "POST", `/parking-sessions/${entry.id}/check-out`, options(guard));
        assert.ok(exit.exitTime);
        assert.equal(exit.monthlyPass.passNumber, entry.monthlyPass.passNumber);
    });

    test("a pending plate stays unique across transfer and can be resubmitted after Admin rejection", async () => {
        const moved = await assignApartment();
        const body = registration(moved);
        const pending = await app.ok(201, "POST", path, options(owner, body));
        await transfer(moved);
        const list = await app.ok(200, "GET", `${path}?status=PENDING`, options(owner));
        assert.deepEqual(list.find(({ id }) => id === pending.id), pending);
        const buyerList = await app.ok(200, "GET", `${path}?status=PENDING`, options(buyer));
        assert.ok(buyerList.every(({ id }) => id !== pending.id));
        await app.expectError(409, "REGISTRATION_EXISTS", "POST", path, options(buyer, body));
        await app.expectError(409, "REGISTRATION_NOT_APPROVED", "POST", passPath(pending),
            options(admin, { period: body.requestedStartDate.slice(0, 7) }));
        await app.ok(200, "POST", `${path}/${pending.id}/review`, options(admin, {
            decision: "REJECTED", note: "Vehicle left the apartment",
        }));
        const replacement = await app.ok(201, "POST", path, options(buyer, body));
        assert.notEqual(replacement.id, pending.id);
        assert.equal(replacement.status, "PENDING");
        const pendingForBuyer = await app.ok(200, "GET", `${path}?status=PENDING`, options(buyer));
        assert.deepEqual(pendingForBuyer.find(({ id }) => id === replacement.id), replacement);
    });

    test("a future registration cannot give the vehicle a monthly ticket today", async () => {
        const { approved, period } = await approveNextMonth();
        const error = await app.expectError(400, "INVALID_INPUT", "POST", passPath(approved), options(admin, { period }));
        assert.deepEqual(error.fields, [{ field: "period", reason: "BEFORE_REQUESTED_START_MONTH" }]);
        assert.equal(await app.prisma.monthly_pass.count({ where: { registration_id: BigInt(approved.id) } }), 0);
        await assertTripTicket(approved);
    });

    test("check-in ignores an early pass issued before the fix without deleting it", async () => {
        const { approved, period } = await approveNextMonth();
        const legacy = await app.prisma.monthly_pass.create({
            data: {
                registration_id: BigInt(approved.id), pass_number: randomUUID(),
                valid_from: new Date(`${period}-01T00:00:00+07:00`),
                valid_until: new Date(`${approved.requestedStartDate}T00:00:00+07:00`),
            },
        });
        await app.expectError(400, "INVALID_INPUT", "POST", passPath(approved), options(admin, { period }));
        await assertTripTicket(approved);
        assert.deepEqual(await app.prisma.monthly_pass.findUnique({
            where: { monthly_pass_id: legacy.monthly_pass_id },
        }), legacy);
    });

    test("check-out charges a trip when the attached legacy pass was issued too early", async () => {
        const { approved, period } = await approveNextMonth();
        const { vehicle_id } = await app.prisma.parking_registration.findUniqueOrThrow({
            where: { registration_id: BigInt(approved.id) },
        });
        const legacy = await app.prisma.monthly_pass.create({
            data: {
                registration_id: BigInt(approved.id), pass_number: randomUUID(),
                valid_from: new Date(`${period}-01T00:00:00+07:00`),
                valid_until: new Date(`${approved.requestedStartDate}T00:00:00+07:00`),
            },
        });
        const ticket = await app.prisma.ticket_type.findUniqueOrThrow({ where: { ticket_code: "MONTHLY" } });
        const visit = await app.prisma.parking_session.create({
            data: {
                vehicle_id, parking_area_id: BigInt(areaId), ticket_type_id: ticket.ticket_type_id,
                monthly_pass_id: legacy.monthly_pass_id, checked_in_by_account_id: BigInt(guard.user.id),
                entry_time: legacy.valid_from,
            },
        });
        const exitPath = `/parking-sessions/${visit.parking_session_id}/check-out`;
        const exit = await app.ok(200, "POST", exitPath, options(guard));
        assert.equal(exit.fee, "30000");
        assert.equal(exit.collectedAmount, "30000");
        assert.ok(exit.receiptNumber);
        assert.deepEqual(await app.ok(200, "POST", exitPath, options(guard)), exit);
    });

    test("January starts in December UTC, includes mid-month requests and is issued only once", async () => {
        const year = businessDate().getUTCFullYear() + 1;
        const approved = await approve(registration(await assignApartment(), `${year}-01-15`));
        const url = passPath(approved);
        await app.expectError(400, "INVALID_INPUT", "POST", url, options(admin, { period: `${year - 1}-12` }));
        const january = options(admin, { period: `${year}-01` });
        const results = await Promise.all([app.request("POST", url, january), app.request("POST", url, january)]);
        assert.deepEqual(results.map(({ status }) => status).sort(), [200, 201]);
        assert.deepEqual(results[0].data, results[1].data);
        const retry = await app.ok(200, "POST", url, january);
        assert.deepEqual(retry, results[0].data);
        assert.equal(retry.monthlyPasses.length, 1);
        const [pass] = retry.monthlyPasses;
        assert.equal(pass.validFrom, `${year - 1}-12-31T17:00:00.000Z`);
        assert.equal(pass.validUntil, `${year}-01-31T17:00:00.000Z`);
        // Verify the stored instants independently of Prisma's timestamp conversion.
        const [stored] = await app.prisma.$queryRaw`
            SELECT to_char(valid_from AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD HH24:MI:SS') AS start,
                   to_char(valid_until AT TIME ZONE 'Asia/Ho_Chi_Minh', 'YYYY-MM-DD HH24:MI:SS') AS finish
            FROM blue_moon.monthly_pass WHERE monthly_pass_id = ${BigInt(pass.id)}
        `;
        assert.deepEqual(stored, { start: `${year}-01-01 00:00:00`, finish: `${year}-02-01 00:00:00` });
        const february = await app.ok(201, "POST", url, options(admin, { period: `${year}-02` }));
        assert.equal(february.monthlyPasses.length, 2);
        assert.equal(february.monthlyPasses[1].validFrom, pass.validUntil);
    });

    test("retrying a valid period recognizes a legacy pass with shifted timestamps by its number", async () => {
        const { approved } = await approveNextMonth();
        const request = options(admin, { period: approved.requestedStartDate.slice(0, 7) });
        const issued = await app.ok(201, "POST", passPath(approved), request);
        const [pass] = issued.monthlyPasses;
        await app.prisma.$executeRaw`
            UPDATE blue_moon.monthly_pass
            SET valid_from = valid_from - interval '7 hours', valid_until = valid_until - interval '7 hours'
            WHERE monthly_pass_id = ${BigInt(pass.id)}
        `;
        const retry = await app.ok(200, "POST", passPath(approved), request);
        assert.deepEqual(retry.monthlyPasses.map(({ id }) => id), [pass.id]);
    });

    test("check-in still honors a valid legacy period after its requested month starts", async () => {
        const body = registration(await assignApartment());
        const approved = await approve(body);
        const period = body.requestedStartDate.slice(0, 7);
        const issued = await app.ok(201, "POST", passPath(approved), options(admin, { period }));
        const [pass] = issued.monthlyPasses;
        await app.prisma.$executeRaw`
            UPDATE blue_moon.monthly_pass
            SET valid_from = valid_from - interval '7 hours'
            WHERE monthly_pass_id = ${BigInt(pass.id)}
        `;
        const entry = await app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId, licensePlate: body.licensePlate,
        }));
        await app.ok(200, "POST", `/parking-sessions/${entry.id}/check-out`, options(guard));
        assert.equal(entry.ticket.code, "MONTHLY");
        assert.equal(entry.monthlyPass.passNumber, pass.passNumber);
    });

    test("lists entrances and exits by latest activity before applying the 200-session limit", async () => {
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Activity order fixture", floor_label: "B1", capacity: 2 },
        });
        const checkIn = () => app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId: area.parking_area_id.toString(), licensePlate: plate(), vehicleType: "CAR",
        }));
        const checkOut = (visit) => app.ok(200, "POST", `/parking-sessions/${visit.id}/check-out`, options(guard));
        const older = await checkIn();
        const newer = await checkIn();
        await checkOut(newer);
        const open = await checkIn();
        await checkOut(older);

        const at = (minute) => new Date(Date.UTC(2026, 0, 1, 0, minute));
        const olderRow = await app.prisma.parking_session.update({
            where: { parking_session_id: BigInt(older.id) },
            data: { entry_time: at(0), exit_time: at(4), collected_at: at(4) },
        });
        await app.prisma.parking_session.update({
            where: { parking_session_id: BigInt(newer.id) },
            data: { entry_time: at(1), exit_time: at(2), collected_at: at(2) },
        });
        await app.prisma.parking_session.update({
            where: { parking_session_id: BigInt(open.id) }, data: { entry_time: at(3) },
        });

        // Backfilled historical visits have newer IDs but must not hide newer activity.
        await app.prisma.parking_session.createMany({
            data: Array.from({ length: 200 }, (_, index) => ({
                vehicle_id: olderRow.vehicle_id,
                parking_area_id: area.parking_area_id,
                ticket_type_id: olderRow.ticket_type_id,
                checked_in_by_account_id: olderRow.checked_in_by_account_id,
                checked_out_by_account_id: olderRow.checked_in_by_account_id,
                entry_time: new Date(Date.UTC(2025, 11, 30, 0, index * 2)),
                exit_time: new Date(Date.UTC(2025, 11, 30, 0, index * 2 + 1)),
            })),
        });

        const listPath = `/parking-sessions?areaId=${area.parking_area_id}`;
        const list = await app.ok(200, "GET", listPath, options(guard));
        assert.equal(list.length, 200);
        assert.deepEqual(list.slice(0, 3).map(({ id }) => id), [older.id, open.id, newer.id]);
        const closed = await app.ok(200, "GET", `${listPath}&open=false`, options(guard));
        assert.deepEqual(closed.slice(0, 2).map(({ id }) => id), [older.id, newer.id]);
        const active = await app.ok(200, "GET", `${listPath}&open=true`, options(guard));
        assert.deepEqual(active.map(({ id }) => id), [open.id]);
        const byPlate = await app.ok(200, "GET", `${listPath}&licensePlate=${older.licensePlate}`, options(guard));
        assert.equal(byPlate[0].id, older.id);
    });

    test("returns every active session even when the lot contains more than 200 vehicles", async () => {
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Active session fixture", floor_label: "B1", capacity: 210 },
        });
        const first = await app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            areaId: area.parking_area_id.toString(), licensePlate: plate(), vehicleType: "CAR",
        }));
        const firstRow = await app.prisma.parking_session.findUniqueOrThrow({ where: { parking_session_id: BigInt(first.id) } });
        const vehicles = await app.prisma.vehicle.createManyAndReturn({
            data: Array.from({ length: 200 }, () => ({ license_plate: plate(), vehicle_type: "CAR" })),
        });
        await app.prisma.parking_session.createMany({ data: vehicles.map((vehicle) => ({
            vehicle_id: vehicle.vehicle_id, parking_area_id: area.parking_area_id,
            ticket_type_id: firstRow.ticket_type_id, checked_in_by_account_id: firstRow.checked_in_by_account_id,
        })) });
        const active = await app.ok(200, "GET", `/parking-sessions?open=true&areaId=${area.parking_area_id}`, options(guard));
        assert.equal(active.length, 201);
        assert.ok(active.some(({ id }) => id === first.id));
    });
});
