import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

// Same readings, rate schedule and apartment area as docs/billing-dataset.md.
const readings = [
    { utilityType: "ELECTRICITY", period: "2026-05", previousReading: "1000", currentReading: "1250", expected: ["250.000", "3500.0000", "875000"] },
    { utilityType: "ELECTRICITY", period: "2026-06", currentReading: "1430.5", expected: ["180.500", "3500.0000", "631750"] },
    { utilityType: "ELECTRICITY", period: "2026-07", currentReading: "1610.5", expected: ["180.000", "3800.0000", "684000"] },
    { utilityType: "ELECTRICITY", period: "2026-08", currentReading: "1700.777", expected: ["90.277", "3800.0000", "343053"] },
    { utilityType: "ELECTRICITY", period: "2026-09", currentReading: "1700.9", expected: ["0.123", "3800.0000", "467"] },
    { utilityType: "WATER", period: "2026-06", previousReading: "50", currentReading: "62.345", expected: ["12.345", "15000.0000", "185175"] },
    { utilityType: "WATER", period: "2026-07", currentReading: "62.345", expected: ["0.000", "18000.0000", "0"] },
    { utilityType: "WATER", period: "2026-08", currentReading: "70.678", expected: ["8.333", "18000.0000", "149994"] },
];

function assertReading(row, expected) {
    assert.deepEqual([row.consumption, row.charge.unitPrice, row.charge.amount], expected);
}

function assertJulyLines(july) {
    const lines = Object.fromEntries(july.lines.map(({ feeCode, quantity, unitPrice, amount }) => [feeCode, [quantity, unitPrice, amount]]));
    assert.equal(july.lines.length, 3);
    assert.deepEqual(lines, {
        MANAGEMENT: ["65.000", "7000.0000", "455000"],
        ELECTRICITY: ["180.000", "3800.0000", "684000"],
        WATER: ["0.000", "18000.0000", "0"],
    });
    assert.equal(july.totalAmount, "1139000");
}

describe("Billing", () => {
    let app;
    let adminToken;
    let apartment;
    let apartmentPath;
    let readingsPath;
    const recorded = [];

    before(async () => {
        app = await startHarness();
        adminToken = (await app.signIn()).accessToken;
        apartment = await app.createApartment();
        apartmentPath = `/apartments/${apartment.id}`;
        readingsPath = `${apartmentPath}/utility-readings`;
        for (const { expected, ...body } of readings) {
            recorded.push(await app.ok(201, "POST", readingsPath, { token: adminToken, body }));
        }
    });
    after(async () => { await app?.close(); });

    function issue(status, period) {
        return app.ok(status, "POST", `${apartmentPath}/invoices`, { token: adminToken, body: { period } });
    }

    test("the eight hand-calculated readings agree with both write and read responses", async () => {
        const listed = await app.ok(200, "GET", readingsPath, { token: adminToken });
        assert.equal(listed.length, readings.length);
        for (const [index, { expected }] of readings.entries()) {
            const { id } = recorded[index];
            assertReading(recorded[index], expected);
            assertReading(listed.find((row) => row.id === id), expected);
        }
    });

    test("recording the same reading is idempotent and changed input conflicts", async () => {
        const { expected, ...body } = readings.at(-1);
        const duplicate = await app.ok(200, "POST", readingsPath, { token: adminToken, body });
        assert.equal(duplicate.id, recorded.at(-1).id);
        assertReading(duplicate, expected);
        const error = await app.expectError(409, "READING_ALREADY_EXISTS", "POST", readingsPath, {
            token: adminToken,
            body: { ...body, currentReading: "71" },
        });
        assert.deepEqual(error.fields, [{ field: "period", reason: "ALREADY_RECORDED" }]);
    });

    test("missing readings block invoice issuance and identify each missing fee", async () => {
        const { id } = await app.createApartment();
        const path = `/apartments/${id}`;
        const preview = await app.ok(200, "GET", `${path}/invoice-preview?period=2026-07`, { token: adminToken });
        assert.equal(preview.issuable, false);
        assert.deepEqual(preview.missing, [
            { feeCode: "ELECTRICITY", reason: "READING_MISSING" },
            { feeCode: "WATER", reason: "READING_MISSING" },
        ]);
        await app.expectError(409, "INVOICE_INPUT_MISSING", "POST", `${path}/invoices`, {
            token: adminToken,
            body: { period: "2026-07" },
        });
    });

    test("July preview and issued invoice have the same lines and total of 1,139,000 VND", async () => {
        const previewPath = `${apartmentPath}/invoice-preview?period=2026-07`;
        const preview = await app.ok(200, "GET", previewPath, { token: adminToken });
        assert.equal(preview.issuable, true);
        assert.deepEqual(preview.missing, []);
        assertJulyLines(preview);

        const issued = await issue(201, "2026-07");
        assert.equal(issued.status, "ISSUED");
        assert.equal(issued.invoiceNumber, `HD-202607-${apartment.apartmentNumber}`);
        assert.equal(issued.outstandingAmount, "1139000");
        assert.equal(issued.paidAmount, "0");
        assertJulyLines(issued);

        const updatedPreview = await app.ok(200, "GET", previewPath, { token: adminToken });
        assert.equal(updatedPreview.issuable, false);
        assert.equal(updatedPreview.issuedInvoiceId, issued.id);
    });

    test("concurrent August issuance creates one invoice and repeat returns that invoice", async () => {
        const path = `${apartmentPath}/invoices`;
        const options = { token: adminToken, body: { period: "2026-08" } };
        const results = await Promise.all([
            app.request("POST", path, options),
            app.request("POST", path, options),
            app.request("POST", path, options),
        ]);
        assert.deepEqual(results.map(({ status }) => status).sort(), [200, 200, 201]);
        const [first] = results;
        assert.ok(results.every(({ data }) => data.id === first.data.id));
        const repeated = await issue(200, "2026-08");
        assert.equal(repeated.id, first.data.id);
        const inDatabase = await app.prisma.invoice.count({
            where: { apartment_id: BigInt(apartment.id), billing_period: new Date("2026-08-01") },
        });
        assert.equal(inDatabase, 1);
    });

    test("issued invoices lock their utility readings and retain the charge breakdown", async () => {
        const path = `${apartmentPath}/invoices`;
        const options = { token: adminToken, body: { period: "2026-07" } };
        const result = await app.request("POST", path, options);
        assert.ok([200, 201].includes(result.status), `July invoice returned ${result.status}`);
        const electricity = recorded.find((reading) => reading.period === "2026-07" && reading.utilityType === "ELECTRICITY");
        await app.expectError(409, "READING_LOCKED", "PATCH", `${readingsPath}/${electricity.id}`, {
            token: adminToken,
            body: { currentReading: "1611" },
        });
        const unchanged = await app.ok(200, "GET", `/invoices/${result.data.id}`, { token: adminToken });
        assertJulyLines(unchanged);
    });
});
