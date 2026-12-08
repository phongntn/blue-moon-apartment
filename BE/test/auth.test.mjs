import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

describe("Auth", () => {
    let app;

    before(async () => { app = await startHarness(); });
    after(async () => { await app?.close(); });

    test("login normalizes the username and /me returns the same profile", async () => {
        const session = await app.signIn("  AdMiN  ");
        assert.equal(session.user.username, "admin");
        assert.equal(session.user.role, "ADMIN");
        assert.deepEqual(await app.ok(200, "GET", "/me", { token: session.accessToken }), session.user);
    });

    test("a wrong password receives INVALID_CREDENTIALS", async () => {
        await app.expectError(401, "INVALID_CREDENTIALS", "POST", "/auth/login", {
            body: { username: "admin", password: "Wrong fixture password" },
        });
    });

    test("/me requires a valid session", async () => {
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me");
    });

    test("refresh rejects a malformed request", async () => {
        await app.expectError(400, "INVALID_INPUT", "POST", "/auth/refresh", { body: {} });
        await app.expectError(400, "INVALID_INPUT", "POST", "/auth/refresh", { body: { refreshToken: "abc" } });
    });

    test("refresh issues a new pair and the new access token works", async () => {
        const session = await app.signIn();
        const rotated = await app.ok(200, "POST", "/auth/refresh", { body: { refreshToken: session.refreshToken } });
        assert.ok(rotated.refreshToken !== session.refreshToken, "refresh token should rotate");
        assert.ok(rotated.accessToken !== session.accessToken, "access token should rotate");
        assert.deepEqual(await app.ok(200, "GET", "/me", { token: rotated.accessToken }), session.user);
    });

    test("reusing the previous refresh token revokes that session", async () => {
        const session = await app.signIn();
        const rotated = await app.ok(200, "POST", "/auth/refresh", { body: { refreshToken: session.refreshToken } });
        for (const refreshToken of [session.refreshToken, rotated.refreshToken]) {
            await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", { body: { refreshToken } });
        }
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: rotated.accessToken });
    });

    test("two overlapping HTTP refreshes issue one pair and revoke that session", async () => {
        const [device, otherDevice] = await Promise.all([app.signIn(), app.signIn()]);
        const options = { body: { refreshToken: device.refreshToken } };
        const tokenHash = createHash("sha256").update(device.refreshToken).digest("hex");
        let refreshes;
        try {
            await app.prisma.$transaction(async (tx) => {
                const [locked] = await tx.$queryRaw`
                    SELECT pg_backend_pid() AS pid FROM blue_moon.auth_session WHERE refresh_token_hash = ${tokenHash} FOR UPDATE
                `;
                assert.ok(locked);
                refreshes = Promise.allSettled([
                    app.request("POST", "/auth/refresh", options),
                    app.request("POST", "/auth/refresh", options),
                ]);

                // Hold the fixture row until both requests reach their database write.
                await app.waitForBlockedQueries(locked.pid, "%UPDATE%auth_session%", 2);
            });
        } finally {
            await refreshes;
        }
        const results = (await refreshes).map((result) => {
            assert.equal(result.status, "fulfilled", result.reason?.message);
            return result.value;
        }).sort((a, b) => a.status - b.status);
        assert.deepEqual(results.map(({ status }) => status), [200, 401]);
        const [winner, rejected] = results;
        assert.equal(rejected.error.code, "INVALID_REFRESH_TOKEN");
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: winner.data.accessToken });
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: device.accessToken });
        await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", {
            body: { refreshToken: winner.data.refreshToken },
        });
        await app.ok(200, "GET", "/me", { token: otherDevice.accessToken });
    });

    test("reuse of an older rotated token also revokes its original session", async () => {
        const original = await app.signIn();
        const refresh = (status, refreshToken) => app.ok(status, "POST", "/auth/refresh", { body: { refreshToken } });
        const next = await refresh(200, original.refreshToken);
        const latest = await refresh(200, next.refreshToken);
        await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", {
            body: { refreshToken: original.refreshToken },
        });
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: latest.accessToken });
    });

    test("logout is idempotent and leaves the other device signed in", async () => {
        const [deviceA, deviceB] = await Promise.all([app.signIn(), app.signIn()]);
        const logout = { body: { refreshToken: deviceA.refreshToken } };
        await app.ok(204, "POST", "/auth/logout", logout);
        await app.ok(204, "POST", "/auth/logout", logout);
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: deviceA.accessToken });
        await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", logout);
        await app.ok(200, "GET", "/me", { token: deviceB.accessToken });
        await app.ok(200, "POST", "/auth/refresh", { body: { refreshToken: deviceB.refreshToken } });
    });

    test("logout during refresh still revokes only the original device session", async () => {
        const [device, otherDevice] = await Promise.all([app.signIn(), app.signIn()]);
        const options = { body: { refreshToken: device.refreshToken } };
        const [refresh] = await Promise.all([
            app.request("POST", "/auth/refresh", options),
            app.ok(204, "POST", "/auth/logout", options),
        ]);
        if (refresh.status === 200) {
            await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: refresh.data.accessToken });
        } else {
            assert.equal(refresh.status, 401);
            assert.equal(refresh.error.code, "INVALID_REFRESH_TOKEN");
        }
        await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: device.accessToken });
        await app.ok(200, "POST", "/auth/refresh", { body: { refreshToken: otherDevice.refreshToken } });
    });

    test("locking a fixture account revokes all its devices and future logins", async () => {
        const admin = await app.signIn();
        const owner = await app.createHomeowner(admin.accessToken);
        const devices = await Promise.all([app.signIn(owner.username), app.signIn(owner.username)]);
        const locked = await app.ok(200, "PATCH", `/accounts/${owner.id}/status`, {
            token: admin.accessToken,
            body: { status: "LOCKED" },
        });
        assert.equal(locked.status, "LOCKED");
        for (const device of devices) {
            await app.expectError(401, "UNAUTHORIZED", "GET", "/me", { token: device.accessToken });
            await app.expectError(401, "INVALID_REFRESH_TOKEN", "POST", "/auth/refresh", {
                body: { refreshToken: device.refreshToken },
            });
        }
        await app.expectError(401, "INVALID_CREDENTIALS", "POST", "/auth/login", {
            body: { username: owner.username, password: "BlueMoonLocal!2026" },
        });
    });
});
