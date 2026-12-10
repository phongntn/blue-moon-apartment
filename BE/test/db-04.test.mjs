import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { Client } from "pg";
import { getTestDatabaseUrl } from "./database-url.mjs";

test("DB 04 keeps apartment status history and payment alerts consistent", async () => {
    const sql = await readFile(new URL("db-04.sql", import.meta.url), "utf8");
    const client = new Client({ connectionString: getTestDatabaseUrl() });
    await client.connect();
    try {
        await client.query(sql);
    } finally {
        await client.end();
    }
});
