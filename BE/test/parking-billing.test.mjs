import assert from "node:assert/strict";
import { randomBytes, randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { currentPeriod, formatPeriod } from "../src/utils/inputs.ts";
import { startHarness } from "./harness.mjs";

const feeCode = "PARKING_MONTHLY";
// Giá fixture, chưa phải biểu giá được duyệt.
const firstRate = { unit: "vé/tháng", unitPrice: "120000", effectiveFrom: "2026-07-01" };
const nextRate = { unitPrice: "160000", effectiveFrom: "2026-09-01" };
const parkingLines = (invoice) => invoice.lines.filter((line) => line.feeCode === feeCode);

describe("Monthly parking on apartment invoices", () => {
    let app;
    let admin;
    let owner;
    let feeTypeId;
    const options = (session, body) => ({ token: session.accessToken, body });
    const adminOptions = (body) => options(admin, body);
    const apartmentPath = (id) => `/apartments/${id}`;
    const preview = (id, period) => app.ok(200, "GET", `${apartmentPath(id)}/invoice-preview?period=${period}`, adminOptions());
    const issue = (status, id, period) => app.ok(status, "POST", `${apartmentPath(id)}/invoices`, adminOptions({ period }));

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        owner = await app.signIn((await app.createHomeowner(admin.accessToken)).username);
        const fees = await app.ok(200, "GET", "/fee-types", adminOptions());
        feeTypeId = fees.find((fee) => fee.code === feeCode).id;
    });
    after(async () => { await app?.close(); });

    async function setup(period) {
        const apartment = await app.createApartment();
        await app.ok(201, "POST", `${apartmentPath(apartment.id)}/ownership-assignments`, adminOptions({
            homeownerAccountId: owner.user.id, reason: "Parking billing fixture",
        }));
        for (const utilityType of ["ELECTRICITY", "WATER"]) {
            await app.ok(201, "POST", `${apartmentPath(apartment.id)}/utility-readings`, adminOptions({
                period, utilityType, previousReading: "0", currentReading: "0",
            }));
        }
        return apartment.id;
    }

    async function addPass(apartmentId, period, startDate = `${period}-01`) {
        const vehicle = await app.prisma.vehicle.create({
            data: { license_plate: randomBytes(6).toString("hex").toUpperCase(), vehicle_type: "CAR" },
        });
        const registration = await app.prisma.parking_registration.create({
            data: {
                apartment_id: BigInt(apartmentId), vehicle_id: vehicle.vehicle_id,
                submitted_by_account_id: BigInt(owner.user.id),
                requested_start_date: new Date(`${startDate}T00:00:00Z`),
            },
        });
        await app.ok(200, "POST", `/parking-registrations/${registration.registration_id}/review`, adminOptions({ decision: "APPROVED" }));
        const data = await app.ok(201, "POST", `/parking-registrations/${registration.registration_id}/monthly-passes`, adminOptions({ period }));
        return { ...data.monthlyPasses[0], plate: vehicle.license_plate };
    }

    function getPass(id) {
        return app.prisma.monthly_pass.findUniqueOrThrow({ where: { monthly_pass_id: BigInt(id) } });
    }

    async function addRate(body) {
        const path = `/fee-types/${feeTypeId}/rates`;
        const response = await app.request("POST", path, adminOptions(body));
        // Allow reruns on the same disposable DB after the next rate has closed the first one.
        if (response.status === 409) {
            const { rates } = (await app.ok(200, "GET", "/fee-types", adminOptions())).find((fee) => fee.id === feeTypeId);
            assert.ok(rates.some((rate) => rate.effectiveFrom === body.effectiveFrom && Number(rate.unitPrice) === Number(body.unitPrice)));
        } else {
            assert.ok([200, 201].includes(response.status), response.error?.code);
        }
    }

    test("missing tariff prevents issuance and leaves the pass unlinked", async () => {
        const period = "2026-06";
        const apartmentId = await setup(period);
        const pass = await addPass(apartmentId, period);
        const draft = await preview(apartmentId, period);
        assert.equal(draft.issuable, false);
        assert.deepEqual(draft.missing, [{ feeCode, reason: "RATE_MISSING" }]);
        await app.expectError(409, "INVOICE_INPUT_MISSING", "POST", `${apartmentPath(apartmentId)}/invoices`, adminOptions({ period }));
        assert.equal((await getPass(pass.id)).invoice_item_id, null);
        assert.equal((await preview(apartmentId, period)).issuedInvoiceId, null);
    });

    test("multiple passes have distinct links after concurrent issuance and retain their snapshots after rate changes", async () => {
        await addRate({ ...firstRate, initialOnly: true });
        await app.expectError(409, "RATE_ALREADY_CONFIGURED", "POST", `/fee-types/${feeTypeId}/rates`, adminOptions({
            ...nextRate, initialOnly: true,
        }));
        const period = "2026-08";
        const apartmentId = await setup(period);
        const passes = [await addPass(apartmentId, period), await addPass(apartmentId, period, `${period}-15`)];
        await app.prisma.monthly_pass.update({
            where: { monthly_pass_id: BigInt(passes[1].id) },
            data: { valid_from: new Date("2026-07-31T10:00:00Z") },
        });
        await addPass(apartmentId, "2026-07");
        const early = await addPass(apartmentId, period);
        await app.prisma.parking_registration.update({
            where: { registration_id: (await getPass(early.id)).registration_id },
            data: { requested_start_date: new Date("2026-09-01T00:00:00Z") },
        });
        const cancelled = await addPass(apartmentId, period);
        await app.prisma.monthly_pass.update({
            where: { monthly_pass_id: BigInt(cancelled.id) }, data: { administrative_status: "CANCELLED" },
        });
        const draft = await preview(apartmentId, period);
        assert.equal(draft.issuable, true);
        assert.equal(draft.totalAmount, "695000");
        const charges = parkingLines(draft);
        assert.deepEqual(charges.map((line) => line.amount), ["120000", "120000"]);
        for (const [index, pass] of passes.entries()) {
            assert.ok(charges[index].description.includes(pass.passNumber));
            assert.equal((await getPass(pass.id)).invoice_item_id, null);
        }
        const path = `${apartmentPath(apartmentId)}/invoices`;
        const results = await Promise.all(Array.from({ length: 3 }, () => app.request("POST", path, adminOptions({ period }))));
        assert.deepEqual(results.map(({ status }) => status).sort(), [200, 200, 201]);
        const invoice = results[0].data;
        for (const result of results) assert.deepEqual(result.data, invoice);
        assert.equal(invoice.totalAmount, draft.totalAmount);
        const items = parkingLines(invoice);
        assert.equal(items.length, passes.length);
        for (const [index, pass] of passes.entries()) {
            assert.equal((await getPass(pass.id)).invoice_item_id.toString(), items[index].id);
        }
        assert.equal((await getPass(cancelled.id)).invoice_item_id, null);
        assert.equal((await getPass(early.id)).invoice_item_id, null);
        await addRate(nextRate);
        const { lines, issuable, issuedInvoiceId } = await preview(apartmentId, period);
        assert.deepEqual({ lines, issuable, issuedInvoiceId }, { lines: draft.lines, issuable: false, issuedInvoiceId: invoice.id });
        assert.deepEqual(await issue(200, apartmentId, period), invoice);
    });

    test("a pre-existing invoice is unaffected by a late pass", async () => {
        const period = "2026-07";
        const apartmentId = await setup(period);
        const old = await issue(201, apartmentId, period);
        const late = await addPass(apartmentId, period);
        assert.deepEqual(await issue(200, apartmentId, period), old);
        const draft = await preview(apartmentId, period);
        assert.deepEqual(parkingLines(draft), []);
        assert.equal(draft.totalAmount, old.totalAmount);
        assert.equal((await getPass(late.id)).invoice_item_id, null);
    });

    test("owner reloads the issued invoice and a partially paid invoice leaves the pass valid at the gate", async () => {
        const period = formatPeriod(currentPeriod());
        const apartmentId = await setup(period);
        const pass = await addPass(apartmentId, period);
        const invoicePath = `/invoices?apartmentId=${apartmentId}`;
        assert.deepEqual(await app.ok(200, "GET", invoicePath, options(owner)), []);
        const issued = await issue(201, apartmentId, period);
        assert.equal(parkingLines(issued)[0].amount, "160000");
        const invoiceDetail = `/invoices/${issued.id}`;
        assert.equal((await app.ok(200, "GET", invoiceDetail, options(owner))).paymentStatus, "UNPAID");
        const payment = await app.ok(201, "POST", "/payments", options(owner, {
            method: "CASH", reference: randomUUID(), allocations: [{ invoiceId: issued.id, amount: "10000" }],
        }));
        assert.equal(payment.status, "PENDING");
        assert.equal((await app.ok(200, "GET", invoiceDetail, options(owner))).paidAmount, "0");
        await app.ok(200, "POST", `/payments/${payment.id}/confirm`, adminOptions({ providerReference: randomUUID() }));
        const paid = await app.ok(200, "GET", invoiceDetail, options(owner));
        assert.equal(paid.paymentStatus, "PARTIALLY_PAID");
        assert.equal(paid.outstandingAmount, "605000");
        const area = await app.prisma.parking_area.create({
            data: { area_code: randomUUID(), area_name: "Billing gate fixture", floor_label: "B1", capacity: 1 },
        });
        const guard = await app.signIn("baove");
        const entry = await app.ok(201, "POST", "/parking-sessions/check-in", options(guard, {
            licensePlate: pass.plate, areaId: area.parking_area_id.toString(),
        }));
        assert.equal(entry.monthlyPass.passNumber, pass.passNumber);
        const exit = await app.ok(200, "POST", `/parking-sessions/${entry.id}/check-out`, options(guard));
        assert.equal(exit.fee, "0");
        assert.equal((await getPass(pass.id)).administrative_status, "ACTIVE");
    });
});
