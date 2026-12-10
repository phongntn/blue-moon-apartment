import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

describe("Account search", () => {
    let app;
    let adminOptions;

    before(async () => {
        app = await startHarness();
        const admin = await app.signIn();
        adminOptions = { token: admin.accessToken };
    });
    after(async () => { await app?.close(); });

    async function search(query = {}) {
        const params = new URLSearchParams(query);
        const result = await app.request("GET", `/accounts?${params}`, adminOptions);
        assert.equal(result.status, 200, result.error?.message);
        assert.equal(result.headers.get("cache-control"), "no-store");
        return result;
    }

    function createHomeowner(username, displayName) {
        return app.ok(201, "POST", "/accounts", {
            ...adminOptions,
            body: {
                username,
                displayName,
                email: `${username}@example.test`,
                password: "FixtureOnly!2026",
            },
        });
    }

    test("requires an authenticated admin", async () => {
        const homeowner = await app.signIn("lan");
        await app.expectError(401, "UNAUTHORIZED", "GET", "/accounts");
        await app.expectError(403, "FORBIDDEN", "GET", "/accounts", { token: homeowner.accessToken });
    });

    test("combines role, status and search and returns an ID usable for ownership assignment", async () => {
        const filters = { role: "HOMEOWNER", status: "ACTIVE" };
        const homeowner = await app.signIn("lan");
        const result = await search({ ...filters, q: "  LAN@BLUE-MOON.TEST  " });
        assert.deepEqual(result.meta, { page: 1, pageSize: 20, total: 1 });
        assert.deepEqual(result.data, [{ ...homeowner.user, status: "ACTIVE" }]);

        const locked = await search({ ...filters, status: "LOCKED", q: "locked" });
        assert.deepEqual(locked.data.map(({ username }) => username), ["locked"]);
        const excludedByStatus = await search({ ...filters, q: "locked" });
        assert.deepEqual(excludedByStatus.data, []);
        assert.equal(excludedByStatus.meta.total, 0);

        const technician = await search({ ...filters, role: "TECHNICIAN", q: "kythuat" });
        assert.deepEqual(technician.data.map(({ username }) => username), ["kythuat"]);
        const excludedByRole = await search({ ...filters, q: "kythuat" });
        assert.deepEqual(excludedByRole.data, []);

        const { id } = await app.createApartment();
        const homeownerAccountId = result.data[0].id;
        const assignment = await app.ok(201, "POST", `/apartments/${id}/ownership-assignments`, {
            ...adminOptions,
            body: { homeownerAccountId, reason: "Assign using account search result" },
        });
        assert.equal(assignment.homeownerAccountId, homeownerAccountId);
    });

    test("paginates accounts with the same display name by numeric ID and preserves the filtered total", async () => {
        const tag = randomBytes(8).toString("hex");
        const displayName = `Account search ${tag}`;
        const first = await createHomeowner(`be17-${tag}-a`, displayName);
        const second = await createHomeowner(`be17-${tag}-b`, displayName);
        const filters = { role: "HOMEOWNER", status: "ACTIVE", q: displayName.toUpperCase(), pageSize: "1" };

        for (const [index, expected] of [[first], [second], []].entries()) {
            const page = index + 1;
            const result = await search({ ...filters, page: String(page) });
            assert.deepEqual(result.data, expected);
            assert.deepEqual(result.meta, { page, pageSize: 1, total: 2 });
        }
    });

    test("treats percent, underscore and backslash as literal search characters", async () => {
        const tag = randomBytes(8).toString("hex");
        const term = `${tag}%_\\Tail`;
        const account = await createHomeowner(`be17-${tag}-literal`, term);
        await createHomeowner(`be17-${tag}-other`, `${tag}XXTail`);

        for (const q of [`${tag}%`, `${tag}%_`, term]) {
            const result = await search({ q });
            assert.deepEqual(result.data, [account]);
            assert.equal(result.meta.total, 1);
        }
    });

    test("rejects invalid search filters and pagination", async () => {
        for (const query of [
            "role=UNKNOWN", "status=UNKNOWN", "page=0", "page=1.5", "pageSize=101",
            "page=1&page=2", "page=2147483649&pageSize=1", `q=${"a".repeat(101)}`,
        ]) {
            await app.expectError(400, "INVALID_INPUT", "GET", `/accounts?${query}`, adminOptions);
        }
    });
});
