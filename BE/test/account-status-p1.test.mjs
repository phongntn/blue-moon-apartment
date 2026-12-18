import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

describe("P1 account status", () => {
    let app;
    let admin;

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
    });
    after(async () => { await app?.close(); });

    const statusPath = (id) => `/accounts/${id}/status`;
    const options = (status, token = admin.accessToken) => ({ token, body: { status } });

    test("lock twice, unlock concurrently and require a fresh session", async () => {
        const owner = await app.createHomeowner(admin.accessToken);
        const oldSession = await app.signIn(owner.username);
        const path = statusPath(owner.id);
        for (let attempt = 0; attempt < 2; attempt++) {
            assert.equal((await app.ok(200, "PATCH", path, options("LOCKED"))).status, "LOCKED");
        }
        await app.expectError(401, "INVALID_CREDENTIALS", "POST", "/auth/login", {
            body: { username: owner.username, password: "BlueMoonLocal!2026" },
        });
        const results = await Promise.all([
            app.ok(200, "PATCH", path, options("ACTIVE")),
            app.ok(200, "PATCH", path, options("ACTIVE")),
        ]);
        assert.deepEqual(results.map((account) => account.status), ["ACTIVE", "ACTIVE"]);
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: oldSession.accessToken });
        await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", {
            body: { refreshToken: oldSession.refreshToken },
        });
        const fresh = await app.signIn(owner.username);
        await app.ok(200, "PATCH", path, options("ACTIVE"));
        await app.ok(200, "GET", "/me", { token: fresh.accessToken });
    });

    test("reject inactive, a different role, missing ID, wrong caller and invalid input", async () => {
        const inactive = await app.createHomeowner(admin.accessToken);
        await app.prisma.user_account.update({
            where: { account_id: BigInt(inactive.id) }, data: { status: "INACTIVE" },
        });
        const path = statusPath(inactive.id);
        for (const status of ["ACTIVE", "LOCKED"]) {
            await app.expectError(409, "ACCOUNT_STATUS_CONFLICT", "PATCH", path, options(status));
        }
        for (const id of [admin.user.id, "9223372036854775807"]) {
            await app.expectError(404, "ACCOUNT_NOT_FOUND", "PATCH", statusPath(id), options("ACTIVE"));
        }
        await app.expectError(401, "UNAUTHORIZED", "PATCH", path);
        const owner = await app.signIn("hung");
        await app.expectError(403, "FORBIDDEN", "PATCH", path, options("ACTIVE", owner.accessToken));
        await app.expectError(400, "INVALID_INPUT", "PATCH", statusPath("0"), options("ACTIVE"));
        for (const body of [{ status: "INACTIVE" }, { status: "ACTIVE", role: "ADMIN" }, {}]) {
            await app.expectError(400, "INVALID_INPUT", "PATCH", path, { token: admin.accessToken, body });
        }
    });

    test("login waiting behind a status write rechecks ACTIVE before inserting a session", async () => {
        const owner = await app.createHomeowner(admin.accessToken);
        const id = BigInt(owner.id);
        let login;
        await app.prisma.$transaction(async (tx) => {
            const [{ pid }] = await tx.$queryRaw`SELECT pg_backend_pid() AS pid`;
            await tx.user_account.update({ where: { account_id: id }, data: { status: "LOCKED" } });
            login = app.request("POST", "/auth/login", {
                body: { username: owner.username, password: "BlueMoonLocal!2026" },
            });
            await app.waitForBlockedQueries(pid, "%FOR SHARE%", 1);
        });
        const result = await login;
        assert.equal(result.status, 401);
        assert.equal(result.error.code, "INVALID_CREDENTIALS");
        assert.equal(await app.prisma.auth_session.count({ where: { account_id: id } }), 0);
    });
});
