export function getTestDatabaseUrl() {
    const value = process.env.TEST_DATABASE_URL;
    if (!value) {
        throw new Error("TEST_DATABASE_URL is missing. Run the PostgreSQL regression setup for your shell in BE/README.md, or set TEST_DATABASE_URL for your disposable database before running this command.");
    }

    const url = URL.parse(value);
    if (!url || !["postgresql:", "postgres:"].includes(url.protocol)
        || !["127.0.0.1", "[::1]", "localhost"].includes(url.hostname)
        || !/^\/blue_moon_test(?:_[a-z0-9_]+)?$/.test(url.pathname)
        || url.search || url.hash) {
        throw new Error("TEST_DATABASE_URL must point to a local blue_moon_test or blue_moon_test_* database, without URL options.");
    }
    return value;
}
