BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- Invoice lines are billed in whole VND, rounded half away from zero, the same
-- rule the utility reading charge preview uses. Requires PostgreSQL 17+.
ALTER TABLE blue_moon.invoice_item
    ALTER COLUMN line_amount SET EXPRESSION AS (round(quantity * unit_price, 0));

COMMIT;
