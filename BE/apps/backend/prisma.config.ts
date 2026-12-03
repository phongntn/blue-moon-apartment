import "dotenv/config";
import { defineConfig, env } from "prisma/config";

const databaseUrl = new URL(env("DATABASE_URL"));
databaseUrl.searchParams.set("schema", "blue_moon");

export default defineConfig({
    schema: "prisma/schema.prisma",
    datasource: {
        url: databaseUrl.toString(),
    },
});
