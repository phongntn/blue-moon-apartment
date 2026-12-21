import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { setTimeout as delay } from "node:timers/promises";
import { startHarness } from "./harness.mjs";

describe("P1 payment reminders", () => {
    let app;
    let admin;
    let former;
    let next;
    let feeType;

    const opts = (session, body) => ({ token: session.accessToken, body });
    const sendPath = (id) => `/invoices/${id}/payment-due-reminder`;
    const receiptPath = (id) => `/alerts/${id}/receipt`;
    const inbox = (session) => app.ok(200, "GET", "/alerts", opts(session));
    const send = (id) => app.ok(200, "POST", sendPath(id), opts(admin));

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        const accounts = await Promise.all([app.createHomeowner(admin.accessToken), app.createHomeowner(admin.accessToken)]);
        [former, next] = await Promise.all(accounts.map((account) => app.signIn(account.username)));
        feeType = await app.prisma.fee_type.findUniqueOrThrow({ where: { fee_code: "MANAGEMENT" } });
    });
    after(async () => { await app?.close(); });

    async function createBill({ owned = true, status = "ISSUED", due = "2025-01-20" } = {}) {
        const apartment = await app.createApartment();
        const assignment = owned ? await app.ok(201, "POST", `/apartments/${apartment.id}/ownership-assignments`, opts(admin, {
            homeownerAccountId: former.user.id, reason: "Reminder regression",
        })) : null;
        const invoice = await app.prisma.invoice.create({
            data: {
                apartment_id: BigInt(apartment.id),
                issued_by_account_id: BigInt(admin.user.id),
                invoice_number: `P1-${randomUUID()}`,
                billing_period: new Date("2025-01-01T00:00:00Z"),
                issued_at: new Date("2025-01-02T00:00:00Z"),
                due_date: new Date(`${due}T00:00:00Z`),
                document_status: status,
                invoice_item: { create: {
                    fee_type_id: feeType.fee_type_id, description: "Fixture line",
                    quantity: "1", unit: "lần", unit_price: "100000",
                } },
            },
        });
        return { apartment, assignment, id: invoice.invoice_id.toString() };
    }

    async function postPayment(invoice, amount) {
        return app.ok(201, "POST", "/payments", opts(former, {
            reference: randomUUID(), method: "CASH", allocations: [{ invoiceId: invoice.id, amount }],
        }));
    }

    function confirm(payment) {
        return app.ok(200, "POST", `/payments/${payment.id}/confirm`, opts(admin, { providerReference: randomUUID() }));
    }

    test("payment filters use expiry and confirmation rejects non-payable invoices", async () => {
        const invoice = await createBill();
        const expired = await postPayment(invoice, "10000");
        await app.prisma.payment.update({
            where: { payment_id: BigInt(expired.id) },
            data: { initiated_at: new Date(Date.now() - 2000), expires_at: new Date(Date.now() - 1000) },
        });
        const pending = await postPayment(invoice, "20000");
        const list = (status) => app.ok(200, "GET", `/payments?status=${status}`, opts(admin));
        const active = await list("PENDING");
        assert.ok(active.every((row) => row.status === "PENDING"));
        assert.ok(active.some((row) => row.id === pending.id));
        assert.ok(!active.some((row) => row.id === expired.id));
        assert.ok((await list("EXPIRED")).some((row) => row.id === expired.id && row.status === "EXPIRED"));
        await app.expectError(409, "PAYMENT_EXPIRED", "POST", `/payments/${expired.id}/confirm`, opts(admin, { providerReference: randomUUID() }));

        await app.prisma.invoice.update({ where: { invoice_id: BigInt(invoice.id) }, data: { document_status: "CANCELLED" } });
        await app.expectError(409, "INVOICE_NOT_PAYABLE", "POST", `/payments/${pending.id}/confirm`, opts(admin, { providerReference: randomUUID() }));
        assert.equal((await app.ok(200, "GET", `/payments/${pending.id}`, opts(admin))).status, "PENDING");
    });

    test("rejects an aggregate payment that exceeds the database amount limit", async () => {
        const error = await app.expectError(400, "INVALID_INPUT", "POST", "/payments", opts(admin, {
            reference: randomUUID(), method: "CASH", allocations: [
                { invoiceId: "1", amount: "9999999999999999" },
                { invoiceId: "2", amount: "1" },
            ],
        }));
        assert.deepEqual(error.fields, [{ field: "allocations", reason: "TOTAL_AMOUNT_TOO_LARGE" }]);
    });

    test("confirmation waiting for the invoice lock rechecks the payment expiry", async () => {
        const invoice = await createBill();
        const payment = await postPayment(invoice, "10000");
        const expiresAt = new Date(Date.now() + 3000);
        await app.prisma.payment.update({ where: { payment_id: BigInt(payment.id) }, data: { expires_at: expiresAt } });
        let request;
        await app.prisma.$transaction(async (tx) => {
            const [{ pid }] = await tx.$queryRaw`SELECT pg_backend_pid() AS pid`;
            await tx.$queryRaw`SELECT invoice_id FROM blue_moon.invoice WHERE invoice_id = ${BigInt(invoice.id)} FOR UPDATE`;
            request = app.request("POST", `/payments/${payment.id}/confirm`, opts(admin, { providerReference: randomUUID() }));
            await app.waitForBlockedQueries(pid, "%FOR UPDATE%", 1);
            await delay(Math.max(expiresAt.getTime() - Date.now() + 100, 0));
        }, { timeout: 8000 });
        const result = await request;
        assert.equal(result.status, 409);
        assert.equal(result.error.code, "PAYMENT_EXPIRED");
    });

    test("uses only successful allocations, delivers once concurrently and hides after full payment", async () => {
        const invoice = await createBill();
        await confirm(await postPayment(invoice, "40000"));
        const pending = await postPayment(invoice, "60000");

        const [a, b] = await Promise.all([send(invoice.id), send(invoice.id)]);
        assert.equal(a.alertId, b.alertId);
        assert.deepEqual([a.outcome, b.outcome].sort(), ["DELIVERED", "UNCHANGED"]);
        assert.deepEqual(await send(invoice.id), { outcome: "UNCHANGED", alertId: a.alertId });
        const reminder = (await inbox(former)).find((row) => row.id === a.alertId);
        assert.equal(reminder.invoiceId, invoice.id);
        assert.equal(reminder.readAt, null);
        assert.ok(reminder.deliveredAt);
        assert.equal((await inbox(next)).some((row) => row.id === a.alertId), false);

        const receipt = () => app.ok(200, "PATCH", receiptPath(a.alertId), opts(former, { read: true }));
        const [first, second] = await Promise.all([receipt(), receipt()]);
        assert.equal(first.id, a.alertId);
        assert.ok(first.readAt);
        assert.deepEqual(second, first);
        assert.equal((await inbox(former)).find((row) => row.id === a.alertId).readAt, first.readAt);

        await confirm(pending);
        assert.deepEqual(await send(invoice.id), { outcome: "NOT_ELIGIBLE", alertId: null });
        assert.equal((await inbox(former)).some((row) => row.id === a.alertId), false);
        await app.expectError(404, "ALERT_NOT_FOUND", "PATCH", receiptPath(a.alertId), opts(former, { read: true }));
        assert.equal(await app.prisma.alert.count({ where: { invoice_id: BigInt(invoice.id) } }), 1);
    });

    test("filters full-before-run, draft, cancelled, future and no current owner", async () => {
        const paid = await createBill();
        await confirm(await postPayment(paid, "100000"));
        const scenarios = [
            [paid, "NOT_ELIGIBLE"],
            [await createBill({ status: "DRAFT" }), "NOT_ELIGIBLE"],
            [await createBill({ status: "CANCELLED" }), "NOT_ELIGIBLE"],
            [await createBill({ due: "2099-01-20" }), "NOT_ELIGIBLE"],
            [await createBill({ owned: false }), "NO_CURRENT_OWNER"],
        ];
        for (const [invoice, outcome] of scenarios) {
            assert.deepEqual(await send(invoice.id), { outcome, alertId: null });
            assert.equal(await app.prisma.alert.count({ where: { invoice_id: BigInt(invoice.id) } }), 0);
        }
    });

    test("transfer cuts access before rerun and adds the new recipient without rewriting history", async () => {
        const invoice = await createBill();
        const { alertId } = await send(invoice.id);
        const readPath = receiptPath(alertId);
        const { readAt } = await app.ok(200, "PATCH", readPath, opts(former, { read: true }));
        await app.ok(201, "POST", `/apartments/${invoice.apartment.id}/ownership-transfers`, opts(admin, {
            homeownerAccountId: next.user.id, expectedAssignmentId: invoice.assignment.id, reason: "Reminder regression transfer",
        }));

        assert.equal((await inbox(former)).some((row) => row.id === alertId), false);
        await app.expectError(404, "ALERT_NOT_FOUND", "PATCH", readPath, opts(former, { read: true }));
        assert.equal((await inbox(next)).some((row) => row.id === alertId), false);
        assert.deepEqual(await send(invoice.id), { outcome: "DELIVERED", alertId });
        assert.equal((await inbox(next)).find((row) => row.id === alertId).readAt, null);
        assert.equal((await inbox(former)).some((row) => row.id === alertId), false);
        const rows = await app.prisma.alert_recipient.findMany({ where: { alert_id: BigInt(alertId) } });
        assert.equal(rows.length, 2);
        assert.equal(rows.find((row) => row.account_id.toString() === former.user.id).read_at.toISOString(), readAt);
    });

    test("waits for the invoice lock and rechecks the debt in a fresh database snapshot", async () => {
        const invoice = await createBill();
        const payment = await postPayment(invoice, "100000");
        let request;
        await app.prisma.$transaction(async (tx) => {
            const [{ pid }] = await tx.$queryRaw`SELECT pg_backend_pid() AS pid`;
            await tx.$queryRaw`SELECT invoice_id FROM blue_moon.invoice WHERE invoice_id = ${BigInt(invoice.id)} FOR UPDATE`;
            request = send(invoice.id);
            await app.waitForBlockedQueries(pid, "%FOR UPDATE%", 1);
            await tx.payment.update({
                where: { payment_id: BigInt(payment.id) },
                data: {
                    status: "SUCCEEDED", confirmed_at: new Date(),
                    provider_reference: randomUUID(), resolved_by_account_id: BigInt(admin.user.id),
                },
            });
        });
        assert.deepEqual(await request, { outcome: "NOT_ELIGIBLE", alertId: null });
    });

    for (const deliveryStatus of ["PENDING", "FAILED"]) {
        test(`delivers a ${deliveryStatus} in-app receipt once and respects a closed reminder`, async () => {
            const invoice = await createBill();
            const alert = await app.prisma.alert.create({
                data: {
                    invoice_id: BigInt(invoice.id), alert_type: "PAYMENT_DUE",
                    title: "Fixture", message: "Existing inbox entry", severity: "INFO",
                    alert_recipient: {
                        create: { account_id: BigInt(former.user.id), delivery_status: deliveryStatus },
                    },
                },
            });
            const id = alert.alert_id.toString();
            assert.equal((await inbox(former)).some((row) => row.id === id), false);
            assert.deepEqual(await send(invoice.id), { outcome: "DELIVERED", alertId: id });
            assert.deepEqual(await send(invoice.id), { outcome: "UNCHANGED", alertId: id });
            assert.equal((await inbox(former)).some((row) => row.id === id), true);

            await app.prisma.alert.update({
                where: { alert_id: alert.alert_id },
                data: { resolved_at: new Date() },
            });
            assert.deepEqual(await send(invoice.id), { outcome: "ALERT_RESOLVED", alertId: id });
            assert.equal((await inbox(former)).some((row) => row.id === id), false);
        });
    }

    test("rejects invalid IDs, missing rows, bad receipt body and unauthorized caller", async () => {
        const missing = "9223372036854775807";
        await app.expectError(401, "UNAUTHORIZED", "GET", "/alerts");
        await app.expectError(403, "FORBIDDEN", "GET", "/alerts", opts(admin));
        await app.expectError(403, "FORBIDDEN", "POST", sendPath(missing), opts(former));
        await app.expectError(400, "INVALID_INPUT", "POST", sendPath("0"), opts(admin));
        await app.expectError(404, "INVOICE_NOT_FOUND", "POST", sendPath(missing), opts(admin));
        await app.expectError(403, "FORBIDDEN", "PATCH", receiptPath(missing), opts(admin, { read: true }));
        await app.expectError(404, "ALERT_NOT_FOUND", "PATCH", receiptPath(missing), opts(former, { read: true }));
        await app.expectError(400, "INVALID_INPUT", "PATCH", receiptPath("0"), opts(former, { read: true }));
        await app.expectError(400, "INVALID_INPUT", "PATCH", receiptPath(missing), opts(former, { read: false }));
    });
});
