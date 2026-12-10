import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { once } from "node:events";
import { setTimeout as delay } from "node:timers/promises";
import { getTestDatabaseUrl } from "./database-url.mjs";

const fixturePassword = "BlueMoonLocal!2026";

export async function startHarness() {
    process.env.DATABASE_URL = getTestDatabaseUrl();
    const { createApp } = await import("../src/app.ts");
    const { prisma } = await import("../src/db.ts");
    const server = createApp(randomBytes(32)).listen(0, "127.0.0.1");
    await once(server, "listening");
    const baseUrl = `http://127.0.0.1:${server.address().port}/api/v1`;

    async function request(method, path, { token, body } = {}) {
        const headers = new Headers();
        if (token) headers.set("Authorization", `Bearer ${token}`);
        if (body !== undefined) headers.set("Content-Type", "application/json");

        const response = await fetch(`${baseUrl}${path}`, {
            method,
            headers,
            body: body === undefined ? undefined : JSON.stringify(body),
            signal: AbortSignal.timeout(10_000),
        });
        const payload = response.status === 204 ? {} : await response.json();
        return {
            status: response.status,
            data: payload.data,
            error: payload.error,
            meta: payload.meta,
            headers: response.headers,
        };
    }

    async function ok(status, method, path, options) {
        const result = await request(method, path, options);
        assert.equal(result.status, status, `${method} ${path} returned ${result.error?.code ?? result.status}`);
        return result.data;
    }

    async function expectError(status, code, method, path, options) {
        const result = await request(method, path, options);
        assert.equal(result.status, status, `${method} ${path} returned ${result.error?.code ?? result.status}`);
        assert.equal(result.error?.code, code, `${method} ${path}`);
        return result.error;
    }

    function signIn(username = "admin") {
        return ok(200, "POST", "/auth/login", { body: { username, password: fixturePassword } });
    }

    async function createHomeowner(adminToken) {
        const username = `test-${randomBytes(8).toString("hex")}`;
        return ok(201, "POST", "/accounts", {
            token: adminToken,
            body: {
                username,
                email: `${username}@blue-moon.test`,
                displayName: "Homeowner fixture",
                password: fixturePassword,
            },
        });
    }

    async function createApartment(area = "65.00") {
        const apartmentNumber = `TEST-${randomBytes(8).toString("hex").toUpperCase()}`;
        const row = await prisma.apartment.create({
            data: {
                apartment_number: apartmentNumber,
                floor_number: 1,
                area,
                bedroom_count: 2,
                sale_status: "SOLD",
                handover_status: "HANDED_OVER",
            },
        });
        return { id: row.apartment_id.toString(), apartmentNumber };
    }

    async function waitForBlockedQueries(blocker, queryPattern, count) {
        const deadline = Date.now() + 2500;
        while (Date.now() < deadline) {
            const [{ waiting }] = await prisma.$queryRaw`
                WITH RECURSIVE blocked(pid) AS (
                    SELECT ${blocker}::int
                    UNION
                    SELECT a.pid FROM pg_stat_activity a JOIN blocked b ON b.pid = ANY(pg_blocking_pids(a.pid))
                    WHERE a.datname = current_database() AND a.wait_event_type = 'Lock'
                )
                SELECT count(*)::int AS waiting FROM pg_stat_activity a JOIN blocked b USING (pid)
                WHERE a.pid <> ${blocker} AND a.query LIKE ${queryPattern}
            `;
            if (waiting >= count) return;
            await delay(15);
        }
        assert.fail(`Expected ${count} requests waiting on fixture lock for ${queryPattern}`);
    }

    async function close() {
        try {
            await new Promise((resolve, reject) => {
                server.close((error) => error ? reject(error) : resolve());
            });
        } finally {
            await prisma.$disconnect();
        }
    }

    return { prisma, request, ok, expectError, signIn, createHomeowner, createApartment, waitForBlockedQueries, close };
}
