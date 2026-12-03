import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "./generated/prisma/client.ts";

const connectionString = process.env.DATABASE_URL;

if (!connectionString) {
    throw new Error("DATABASE_URL is required");
}

const adapter = new PrismaPg(
    { connectionString, connectionTimeoutMillis: 2000 },
    { schema: "blue_moon" },
);

export const prisma = new PrismaClient({ adapter });
