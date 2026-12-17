import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { businessDate, formatDateOnly } from "../src/utils/inputs.ts";
import { startHarness } from "./harness.mjs";

const period = "2026-07";
const cancelFeedback = { status: "CANCELLED", expectedStatus: "NEW" };

describe("Access after ownership transfer", () => {
    let app;
    let admin;
    let former;
    let current;
    let categoryId;
    let transferred;
    let retained;
    let mixed;
    let rejected;
    let transferredOnly;
    let movedFeedback;
    let keptFeedback;
    let inProgressFeedback;

    const options = (session, body) => ({ token: session.accessToken, body });
    const paymentPath = (payment) => `/payments/${payment.id}`;
    const feedbackPath = (feedback) => `/service-requests/${feedback.id}`;

    async function prepareApartment() {
        const { id } = await app.createApartment();
        const path = `/apartments/${id}`;
        const assigned = await app.ok(201, "POST", `${path}/ownership-assignments`, options(admin, {
            homeownerAccountId: former.user.id, reason: "Initial assignment for regression",
        }));
        for (const utilityType of ["ELECTRICITY", "WATER"]) {
            await app.ok(201, "POST", `${path}/utility-readings`, options(admin, {
                period, utilityType, previousReading: "0", currentReading: "10",
            }));
        }
        const invoice = await app.ok(201, "POST", `${path}/invoices`, options(admin, { period }));
        return { id, assignmentId: assigned.id, invoice };
    }

    function paymentInput(allocations) {
        return { reference: randomUUID(), method: "CASH", allocations };
    }

    async function createPayment(allocations) {
        const body = paymentInput(allocations);
        const payment = await app.ok(201, "POST", "/payments", options(former, body));
        return { ...payment, body };
    }

    function sendFeedback(session, apartment) {
        return app.ok(201, "POST", "/service-requests", options(session, {
            apartmentId: apartment.id, categoryId, title: "Elevator inspection", description: "Please inspect the doors.",
        }));
    }

    function assertVisibleAllocation(payment, apartment, amount) {
        assert.equal(payment.amount, amount);
        assert.deepEqual(payment.allocations.map((a) => [a.apartmentId, a.invoiceId, a.amount]), [[apartment.id, apartment.invoice.id, amount]]);
        assert.equal(payment.initiatedBy, null);
        assert.equal(payment.resolvedBy, null);
    }

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        const [previousOwner, nextOwner] = await Promise.all([
            app.createHomeowner(admin.accessToken), app.createHomeowner(admin.accessToken),
        ]);
        [former, current] = await Promise.all([app.signIn(previousOwner.username), app.signIn(nextOwner.username)]);
        [transferred, retained] = await Promise.all([prepareApartment(), prepareApartment()]);
        const allocations = [{ invoiceId: transferred.invoice.id, amount: "100" }, { invoiceId: retained.invoice.id, amount: "250" }];
        mixed = await createPayment(allocations);
        rejected = await createPayment(allocations);
        transferredOnly = await createPayment([allocations[0]]);
        const categories = await app.ok(200, "GET", "/request-categories", options(former));
        categoryId = categories[0].id;
        movedFeedback = await sendFeedback(former, transferred);
        keptFeedback = await sendFeedback(former, retained);
        inProgressFeedback = await sendFeedback(former, transferred);
        await app.ok(200, "POST", `${feedbackPath(inProgressFeedback)}/status`, options(admin, {
            status: "IN_PROGRESS", expectedStatus: "NEW",
        }));

        await app.ok(201, "POST", `/apartments/${transferred.id}/ownership-transfers`, options(admin, {
            homeownerAccountId: current.user.id, expectedAssignmentId: transferred.assignmentId, reason: "Change of owner",
        }));
    });
    after(async () => { await app?.close(); });

    test("old and new owners see only current apartments across invoices and payments", async () => {
        await app.expectError(404, "INVOICE_NOT_FOUND", "GET", `/invoices/${transferred.invoice.id}`, options(former));
        await app.ok(200, "GET", `/invoices/${transferred.invoice.id}`, options(current));
        await app.ok(200, "GET", `/invoices/${retained.invoice.id}`, options(former));
        await app.expectError(404, "PAYMENT_NOT_FOUND", "GET", paymentPath(transferredOnly), options(former));
        assertVisibleAllocation(await app.ok(200, "GET", paymentPath(transferredOnly), options(current)), transferred, "100");
        for (const [session, apartment, amount] of [[former, retained, "250"], [current, transferred, "100"]]) {
            const list = await app.ok(200, "GET", "/payments", options(session));
            assertVisibleAllocation(list.find(({ id }) => id === mixed.id), apartment, amount);
            assertVisibleAllocation(await app.ok(200, "GET", paymentPath(mixed), options(session)), apartment, amount);
        }
        const list = await app.ok(200, "GET", "/payments", options(former));
        assert.ok(list.every(({ id }) => id !== transferredOnly.id));
    });

    test("idempotent payment retry uses current scope and keeps references and holds consistent", async () => {
        const retry = await app.ok(200, "POST", "/payments", options(former, mixed.body));
        assert.equal(retry.id, mixed.id);
        assertVisibleAllocation(retry, retained, "250");
        await app.expectError(404, "PAYMENT_NOT_FOUND", "POST", "/payments", options(former, transferredOnly.body));
        await app.expectError(409, "PAYMENT_REFERENCE_USED", "POST", "/payments", options(current, mixed.body));
        const newPayment = { ...transferredOnly.body, reference: randomUUID() };
        const error = await app.expectError(409, "ALLOCATION_REJECTED", "POST", "/payments", options(former, newPayment));
        assert.deepEqual(error.fields, [{ field: "allocations[0].invoiceId", reason: "INVOICE_NOT_FOUND" }]);

        const invoice = await app.ok(200, "GET", `/invoices/${retained.invoice.id}`, options(former));
        const body = paymentInput([{ invoiceId: invoice.id, amount: invoice.payableAmount }]);
        const results = await Promise.all([
            app.request("POST", "/payments", options(former, body)),
            app.request("POST", "/payments", options(former, body)),
        ]);
        assert.deepEqual(results.map(({ status }) => status).sort(), [200, 201]);
        const [first, second] = results.map(({ data }) => data);
        assert.equal(first.id, second.id);
        const stored = await app.prisma.payment.findUnique({
            where: { payment_reference: body.reference }, include: { payment_allocation: true },
        });
        assert.equal(stored.payment_id.toString(), first.id);
        assert.equal(stored.payment_allocation.length, 1);
        for (let attempt = 0; attempt < 2; attempt++) {
            const cancelled = await app.ok(200, "POST", `${paymentPath(first)}/cancel`, options(former));
            assert.equal(cancelled.status, "CANCELLED");
            assertVisibleAllocation(cancelled, retained, invoice.payableAmount);
        }
    });

    test("whole payment cancellation requires current scope and Admin retains original audit data", async () => {
        for (const session of [former, current]) {
            await app.expectError(404, "PAYMENT_NOT_FOUND", "POST", `${paymentPath(mixed)}/cancel`, options(session));
        }
        await app.expectError(404, "PAYMENT_NOT_FOUND", "POST", `${paymentPath(transferredOnly)}/cancel`, options(former));
        const providerReference = randomUUID();
        const confirmation = await app.ok(200, "POST", `${paymentPath(mixed)}/confirm`, options(admin, { providerReference }));
        assert.equal(confirmation.status, "SUCCEEDED");
        assert.equal(confirmation.amount, "350");
        assert.equal(confirmation.initiatedBy.id, former.user.id);
        assert.equal(confirmation.resolvedBy.id, admin.user.id);
        await app.ok(200, "POST", `${paymentPath(rejected)}/reject`, options(admin, { reason: "Fixture reconciliation note" }));

        const oldRetry = await app.ok(200, "POST", "/payments", options(former, mixed.body));
        const newDetail = await app.ok(200, "GET", paymentPath(mixed), options(current));
        assertVisibleAllocation(oldRetry, retained, "250");
        assertVisibleAllocation(newDetail, transferred, "100");
        assert.equal(oldRetry.providerReference, null);
        assert.equal(newDetail.providerReference, null);
        const ownList = await app.ok(200, "GET", "/payments?status=FAILED", options(current));
        assert.equal(ownList.find(({ id }) => id === rejected.id).failureReason, null);
        const adminDetails = await app.ok(200, "GET", paymentPath(mixed), options(admin));
        assert.equal(adminDetails.providerReference, providerReference);
        assert.equal(adminDetails.allocations.length, 2);
        const cancelled = await app.ok(200, "POST", `${paymentPath(transferredOnly)}/cancel`, options(admin));
        assert.equal(cancelled.status, "CANCELLED");
    });

    test("feedback follows the apartment and records the author and current owner's actions", async () => {
        const oldList = await app.ok(200, "GET", "/service-requests", options(former));
        assert.deepEqual(oldList.map(({ id }) => id), [keptFeedback.id]);
        assert.deepEqual(await app.ok(200, "GET", `/service-requests?apartmentId=${transferred.id}`, options(former)), []);
        const currentList = await app.ok(200, "GET", `/service-requests?apartmentId=${transferred.id}`, options(current));
        assert.deepEqual(currentList.map(({ id }) => id), [inProgressFeedback.id, movedFeedback.id]);
        await app.expectError(404, "REQUEST_NOT_FOUND", "GET", feedbackPath(movedFeedback), options(former));
        await app.expectError(404, "REQUEST_NOT_FOUND", "GET", feedbackPath(keptFeedback), options(current));
        await app.expectError(404, "REQUEST_NOT_FOUND", "POST", `${feedbackPath(movedFeedback)}/status`, options(former, cancelFeedback));
        await app.expectError(403, "APARTMENT_NOT_OWNED", "POST", "/service-requests", options(former, {
            apartmentId: transferred.id, categoryId, title: "Scope check", description: "Scope check",
        }));

        const original = await app.ok(200, "GET", feedbackPath(movedFeedback), options(current));
        assert.deepEqual(original.submittedBy, { id: former.user.id, displayName: former.user.displayName });
        assert.equal(original.history[0].recordedBy.id, former.user.id);
        const statusPath = `${feedbackPath(movedFeedback)}/status`;
        const cancelled = await app.ok(200, "POST", statusPath, options(current, cancelFeedback));
        assert.equal(cancelled.status, "CANCELLED");
        assert.deepEqual(cancelled.history[0], original.history[0]);
        assert.equal(cancelled.history[1].recordedBy.id, current.user.id);
        const repeated = await app.ok(200, "POST", statusPath, options(current, cancelFeedback));
        assert.deepEqual(repeated.history, cancelled.history);
        await app.expectError(409, "TRANSITION_NOT_ALLOWED", "POST", `${feedbackPath(inProgressFeedback)}/status`, options(current, {
            ...cancelFeedback, expectedStatus: "IN_PROGRESS",
        }));
        const newFeedback = await sendFeedback(current, transferred);
        assert.equal(newFeedback.submittedBy.id, current.user.id);
        await app.ok(200, "POST", `${feedbackPath(keptFeedback)}/status`, options(former, cancelFeedback));
    });

    test("queued homeowner writes recheck ownership after a concurrent transfer commits", async () => {
        const apartment = await prepareApartment();
        const payment = paymentInput([{ invoiceId: apartment.invoice.id, amount: "100" }]);
        const parking = {
            apartmentId: apartment.id, licensePlate: randomUUID().slice(-12).toUpperCase(),
            vehicleType: "CAR", requestedStartDate: formatDateOnly(businessDate()),
        };
        const buyerParking = { ...parking, licensePlate: randomUUID().slice(-12).toUpperCase() };
        const operations = [];

        try {
            await app.prisma.$transaction(async (tx) => {
                const [{ pid }] = await tx.$queryRaw`
                    SELECT pg_backend_pid() AS pid FROM blue_moon.apartment WHERE apartment_id = ${BigInt(apartment.id)} FOR UPDATE
                `;
                operations.push(Promise.allSettled([
                    app.ok(201, "POST", `/apartments/${apartment.id}/ownership-transfers`, options(admin, {
                        homeownerAccountId: current.user.id, expectedAssignmentId: apartment.assignmentId, reason: "Concurrent transfer",
                    })),
                ]));
                await app.waitForBlockedQueries(pid, "%blue_moon.apartment%FOR UPDATE%", 1);

                operations.push(Promise.allSettled([
                    app.expectError(409, "ALLOCATION_REJECTED", "POST", "/payments", options(former, payment)),
                    app.expectError(403, "APARTMENT_NOT_OWNED", "POST", "/service-requests", options(former, {
                        apartmentId: apartment.id, categoryId, title: "Queued feedback", description: "Submitted while ownership is changing.",
                    })),
                    app.expectError(403, "APARTMENT_NOT_OWNED", "POST", "/parking-registrations", options(former, parking)),
                    app.ok(201, "POST", "/parking-registrations", options(current, buyerParking)),
                ]));
                await app.waitForBlockedQueries(pid, "%blue_moon.apartment%FOR SHARE%", 4);
            }, { timeout: 6500 });
        } finally {
            const settled = (await Promise.all(operations)).flat();
            for (const result of settled) {
                if (result.status === "rejected") throw result.reason;
            }
        }
        assert.equal(await app.prisma.payment.count({ where: { payment_reference: payment.reference } }), 0);
        assert.equal(await app.prisma.service_request.count({ where: { apartment_id: BigInt(apartment.id) } }), 0);
        assert.equal(await app.prisma.vehicle.count({ where: { license_plate: parking.licensePlate } }), 0);
        const registrations = await app.prisma.parking_registration.findMany({
            where: { apartment_id: BigInt(apartment.id) },
            select: { submitted_by_account_id: true, vehicle: { select: { license_plate: true } } },
        });
        assert.deepEqual(registrations, [{
            submitted_by_account_id: BigInt(current.user.id), vehicle: { license_plate: buyerParking.licensePlate },
        }]);
    });
});
