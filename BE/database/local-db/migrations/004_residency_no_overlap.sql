BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- Allow consecutive stays that meet on the same day, including across apartments.
ALTER TABLE blue_moon.residency
    ADD CONSTRAINT ex_residency_resident_period
    EXCLUDE USING gist (
        resident_id WITH =,
        daterange(move_in_date, move_out_date, '[)') WITH &&
    );

COMMIT;
