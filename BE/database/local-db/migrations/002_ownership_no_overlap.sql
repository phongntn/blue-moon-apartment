BEGIN;

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;
SET LOCAL search_path TO pg_catalog, public;

-- Hai khoảng liên tiếp được phép dùng chung mốc kết thúc/bắt đầu.
-- effective_until NULL là khoảng không có mốc kết thúc.
ALTER TABLE blue_moon.ownership_assignment
    ADD CONSTRAINT ex_ownership_apartment_period
    EXCLUDE USING gist (
        apartment_id WITH =,
        tstzrange(effective_from, effective_until, '[)') WITH &&
    );

COMMIT;
