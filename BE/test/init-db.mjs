import { readdir, readFile } from "node:fs/promises";
import { Client } from "pg";
import { getTestDatabaseUrl } from "./database-url.mjs";

const base = new URL("../database/", import.meta.url);
const migrations = new URL("local-db/migrations/", base);
const files = (await readdir(migrations)).filter(name => /^\d{3}_.+\.sql$/.test(name)).sort();
const scripts = [
    new URL("blue_moon_postgresql.sql", base),
    ...files.map(name => new URL(name, migrations)),
    new URL("local-db/seed.sql", base),
];

const client = new Client({ connectionString: getTestDatabaseUrl() });
await client.connect();
try {
    for (const script of scripts) {
        console.log(`Applying ${script.pathname.split("/").at(-1)}`);
        await client.query(await readFile(script, "utf8"));
    }
} finally {
    await client.end();
}
