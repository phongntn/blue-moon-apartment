import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { startHarness } from "./harness.mjs";

describe("Ownership", () => {
    let app;
    let admin;
    let previousOwner;
    let nextOwner;

    before(async () => {
        app = await startHarness();
        admin = await app.signIn();
        const owners = await Promise.all([
            app.createHomeowner(admin.accessToken),
            app.createHomeowner(admin.accessToken),
        ]);
        [previousOwner, nextOwner] = await Promise.all(owners.map(({ username }) => app.signIn(username)));
    });
    after(async () => { await app?.close(); });

    function assign(apartmentId, owner = previousOwner) {
        return app.ok(201, "POST", `/apartments/${apartmentId}/ownership-assignments`, {
            token: admin.accessToken,
            body: { homeownerAccountId: owner.user.id, reason: "Fixture's initial owner" },
        });
    }

    test("admin assigns an unowned apartment and the homeowner can read it", async () => {
        const { id } = await app.createApartment();
        const detail = (token) => app.ok(200, "GET", `/apartments/${id}`, { token });
        assert.equal((await detail(admin.accessToken)).currentOwnership, null);
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", `/apartments/${id}`, { token: previousOwner.accessToken });

        const assignment = await assign(id);
        assert.equal(assignment.apartmentId, id);
        assert.equal(assignment.homeownerAccountId, previousOwner.user.id);
        assert.equal(assignment.effectiveUntil, null);
        assert.deepEqual((await detail(admin.accessToken)).currentOwnership, {
            assignmentId: assignment.id,
            homeownerAccountId: previousOwner.user.id,
        });
        assert.equal(Object.hasOwn(await detail(previousOwner.accessToken), "currentOwnership"), false);
    });

    test("a duplicate initial assignment receives APARTMENT_ALREADY_ASSIGNED", async () => {
        const { id } = await app.createApartment();
        await assign(id);
        await app.expectError(409, "APARTMENT_ALREADY_ASSIGNED", "POST", `/apartments/${id}/ownership-assignments`, {
            token: admin.accessToken,
            body: { homeownerAccountId: nextOwner.user.id, reason: "Duplicate fixture assignment" },
        });
    });

    test("homeowners cannot assign or transfer an apartment", async () => {
        const { id } = await app.createApartment();
        const assignment = await assign(id);
        const body = { homeownerAccountId: nextOwner.user.id, reason: "Fixture transfer" };
        const token = previousOwner.accessToken;
        await app.expectError(403, "FORBIDDEN", "POST", `/apartments/${id}/ownership-assignments`, { token, body });
        await app.expectError(403, "FORBIDDEN", "POST", `/apartments/${id}/ownership-transfers`, {
            token,
            body: { ...body, expectedAssignmentId: assignment.id },
        });
    });

    test("transferring with another apartment's expectedAssignmentId receives OWNERSHIP_CHANGED", async () => {
        const [apartment, other] = await Promise.all([app.createApartment(), app.createApartment()]);
        const current = await assign(apartment.id);
        const wrong = await assign(other.id);
        const token = admin.accessToken;
        await app.expectError(409, "OWNERSHIP_CHANGED", "POST", `/apartments/${apartment.id}/ownership-transfers`, {
            token,
            body: { expectedAssignmentId: wrong.id, homeownerAccountId: nextOwner.user.id, reason: "Fixture transfer" },
        });
        const detail = await app.ok(200, "GET", `/apartments/${apartment.id}`, { token });
        assert.equal(detail.currentOwnership.assignmentId, current.id);
    });

    test("transfer preserves history and scopes existing sessions to each owner's current apartments", async () => {
        const [apartment, retained] = await Promise.all([app.createApartment(), app.createApartment()]);
        const previous = await assign(apartment.id);
        await assign(retained.id);
        const apartmentPath = `/apartments/${apartment.id}`;
        const path = `${apartmentPath}/ownership-transfers`;
        const token = admin.accessToken;
        const body = { expectedAssignmentId: previous.id, homeownerAccountId: nextOwner.user.id, reason: "Fixture transfer" };
        const updated = await app.ok(201, "POST", path, { token, body });
        assert.equal(updated.previousAssignmentId, previous.id);
        assert.equal(updated.homeownerAccountId, nextOwner.user.id);
        await app.expectError(409, "OWNERSHIP_CHANGED", "POST", path, { token, body });

        const oldApartments = await app.ok(200, "GET", "/apartments", { token: previousOwner.accessToken });
        const newApartments = await app.ok(200, "GET", "/apartments", { token: nextOwner.accessToken });
        assert.deepEqual(oldApartments.filter(({ id }) => [apartment.id, retained.id].includes(id)).map(({ id }) => id), [retained.id]);
        assert.deepEqual(newApartments.filter(({ id }) => [apartment.id, retained.id].includes(id)).map(({ id }) => id), [apartment.id]);
        await app.expectError(404, "APARTMENT_NOT_FOUND", "GET", apartmentPath, { token: previousOwner.accessToken });
        await app.ok(200, "GET", apartmentPath, { token: nextOwner.accessToken });
        await app.ok(200, "GET", `/apartments/${retained.id}`, { token: previousOwner.accessToken });

        const history = await app.prisma.ownership_assignment.findMany({
            where: { apartment_id: BigInt(apartment.id) },
            orderBy: { effective_from: "asc" },
        });
        assert.deepEqual(history.map((row) => row.assignment_id.toString()), [previous.id, updated.id]);
        assert.equal(history[0].effective_until?.toISOString(), history[1].effective_from.toISOString());
        assert.equal(history[1].effective_until, null);
    });
});
