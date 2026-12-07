BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- A billing period is a whole month, so each rate starts and ends on the 1st.
-- Together with the exclusion below, every period resolves to at most one rate.
ALTER TABLE blue_moon.fee_rate
    ADD CONSTRAINT fee_rate_month_boundaries_check
        CHECK (
            EXTRACT(DAY FROM effective_from) = 1
            AND (effective_until IS NULL OR EXTRACT(DAY FROM effective_until) = 1)
        ),
    ADD CONSTRAINT ex_fee_rate_period
        EXCLUDE USING gist (
            fee_type_id WITH =,
            daterange(effective_from, effective_until, '[)') WITH &&
        );

COMMIT;
