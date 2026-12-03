import { randomBytes } from "node:crypto";

const password = process.env.BLUE_MOON_DB_PASSWORD;
if (!password) {
    throw new Error("BLUE_MOON_DB_PASSWORD is required.");
}

process.env.DATABASE_URL =
    `postgresql://blue_moon:${encodeURIComponent(password)}@db:5432/blue_moon`;
process.env.AUTH_JWT_SECRET ||= randomBytes(32).toString("hex");

await import("./src/server.ts");
