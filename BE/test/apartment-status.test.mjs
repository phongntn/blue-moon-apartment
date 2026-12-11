import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

const sale = { saleStatus: "UNSOLD", expected: "SOLD" };
const handover = { handoverStatus: "NOT_HANDED_OVER", expected: "HANDED_OVER" };
const bearer = ({ accessToken }) => ({ token: accessToken });

describe("Apartment status", () => {
    let app;
    let admin;

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
    });
    after(async () => { await app?.close(); });

    test("rejects malformed changes, invalid IDs, missing apartments and no-op changes", async () => {
        const { id } = await app.createApartment();
        const path = `/apartments/${id}/status`;
        const options = bearer(admin);

        for (const body of [{}, { saleStatus: "UNSOLD" }, { ...sale, ...handover },
            { ...sale, expected: "HANDED_OVER" }, { ...sale, extra: true }]) {
            await app.expectError(400, "INVALID_INPUT", "POST", path, { ...options, body });
        }
        await app.expectError(400, "INVALID_APARTMENT_ID", "POST", "/apartments/A101/status", { ...options, body: sale });
        await app.expectError(400, "INVALID_APARTMENT_ID", "GET", "/apartments/A101/status-history", options);
        await app.expectError(404, "APARTMENT_NOT_FOUND", "POST", "/apartments/9223372036854775807/status", { ...options, body: sale });
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", "/apartments/9223372036854775807/status-history", options);
        await app.expectError(409, "SAME_STATUS", "POST", path, { ...options, body: { ...sale, saleStatus: "SOLD" } });
        assert.deepEqual(await app.ok(200, "GET", `${path}-history`, options), []);
    });

    test("changes one field at a time and returns the newest history first", async () => {
        const { id } = await app.createApartment();
        const path = `/apartments/${id}`;
        const options = bearer(admin);

        const sold = await app.ok(200, "POST", `${path}/status`, { ...options, body: sale });
        assert.deepEqual([sold.id, sold.saleStatus, sold.handoverStatus], [id, "UNSOLD", "HANDED_OVER"]);
        assert.deepEqual(
            [sold.change.changeType, sold.change.previousStatus, sold.change.newStatus],
            ["SALE_STATUS", "SOLD", "UNSOLD"],
        );
        assert.deepEqual(await app.ok(200, "GET", `${path}/status-history`, options), [sold.change]);
        await app.expectError(409, "STATUS_CHANGED", "POST", `${path}/status`, { ...options, body: sale });

        const handed = await app.ok(200, "POST", `${path}/status`, { ...options, body: handover });
        assert.deepEqual([handed.saleStatus, handed.handoverStatus], ["UNSOLD", "NOT_HANDED_OVER"]);
        assert.deepEqual(
            [handed.change.changeType, handed.change.previousStatus, handed.change.newStatus],
            ["HANDOVER_STATUS", "HANDED_OVER", "NOT_HANDED_OVER"],
        );
        const detail = await app.ok(200, "GET", path, options);
        assert.deepEqual([detail.saleStatus, detail.handoverStatus], ["UNSOLD", "NOT_HANDED_OVER"]);
        assert.deepEqual(await app.ok(200, "GET", `${path}/status-history`, options), [handed.change, sold.change]);
    });

    test("history follows current ownership and only admins can write", async () => {
        const { id } = await app.createApartment();
        const path = `/apartments/${id}`;
        const history = `${path}/status-history`;
        const options = bearer(admin);
        const [owner, outsider, technician] = await Promise.all([
            app.signIn("hung"), app.signIn("lan"), app.signIn("kythuat"),
        ]);
        const assignment = await app.ok(201, "POST", `${path}/ownership-assignments`, {
            ...options, body: { homeownerAccountId: owner.user.id, reason: "Initial test owner" },
        });

        await app.expectError(401, "UNAUTHORIZED", "GET", history);
        await app.expectError(401, "UNAUTHORIZED", "POST", `${path}/status`, { body: sale });
        await app.expectError(403, "FORBIDDEN", "GET", history, bearer(technician));
        await app.expectError(403, "FORBIDDEN", "POST", `${path}/status`, { ...bearer(owner), body: sale });
        assert.deepEqual(await app.ok(200, "GET", history, bearer(owner)), []);

        const updated = await app.ok(200, "POST", `${path}/status`, { ...options, body: sale });
        assert.deepEqual(await app.ok(200, "GET", history, bearer(owner)), [updated.change]);
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", history, bearer(outsider));

        await app.ok(201, "POST", `${path}/ownership-transfers`, {
            ...options, body: {
                expectedAssignmentId: assignment.id,
                homeownerAccountId: outsider.user.id,
                reason: "Test access after transfer",
            },
        });
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", history, bearer(owner));
        assert.deepEqual(await app.ok(200, "GET", history, bearer(outsider)), [updated.change]);
    });

    test("two overlapping Admin requests record exactly one change", async () => {
        const seedAdmin = await app.prisma.user_account.findUniqueOrThrow({
            where: { username: admin.user.username },
            select: { role_id: true, password_hash: true },
        });
        const username = `status-admin-${randomUUID()}`;
        await app.prisma.user_account.create({
            data: { ...seedAdmin, username, display_name: "Status test admin", email: `${username}@blue-moon.test` },
        });
        const admins = [admin, await app.signIn(username)];
        const { id } = await app.createApartment();
        const path = `/apartments/${id}/status`;
        let replies;

        try {
            await app.prisma.$transaction(async (tx) => {
                const [{ pid }] = await tx.$queryRaw`
                    SELECT pg_backend_pid() AS pid FROM blue_moon.apartment
                    WHERE apartment_id = ${BigInt(id)} FOR NO KEY UPDATE
                `;
                replies = Promise.allSettled(admins.map((actor) =>
                    app.request("POST", path, { ...bearer(actor), body: sale }),
                ));
                await app.waitForBlockedQueries(pid, "%blue_moon.apartment%FOR NO KEY UPDATE%", 2);
            });
        } finally {
            await replies;
        }

        const results = (await replies).map((reply) => {
            if (reply.status === "rejected") throw reply.reason;
            return reply.value;
        });
        assert.deepEqual(results.map(({ status }) => status).sort((a, b) => a - b), [200, 409]);
        assert.equal(results.find(({ status }) => status === 409).error.code, "STATUS_CHANGED");
        const winner = results.findIndex(({ status }) => status === 200);
        assert.equal(results[winner].data.saleStatus, "UNSOLD");

        const rows = await app.prisma.apartment_status_history.findMany({ where: { apartment_id: BigInt(id) } });
        assert.equal(rows.length, 1);
        assert.deepEqual(
            [rows[0].change_type, rows[0].previous_status, rows[0].new_status, rows[0].recorded_by_account_id.toString()],
            ["SALE_STATUS", "SOLD", "UNSOLD", admins[winner].user.id],
        );
    });
});
