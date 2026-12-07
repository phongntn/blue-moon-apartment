BEGIN;

SET LOCAL search_path TO pg_catalog, public;

-- Only cars and motorbikes are handled; each area takes one kind.
ALTER TABLE blue_moon.vehicle
    ADD CONSTRAINT vehicle_type_check CHECK (vehicle_type IN ('CAR', 'MOTORBIKE'));

ALTER TABLE blue_moon.parking_area
    ADD COLUMN allowed_vehicle_type VARCHAR(20) NOT NULL DEFAULT 'CAR'
        CHECK (allowed_vehicle_type IN ('CAR', 'MOTORBIKE'));

-- Per-trip tickets carry the fee charged at exit. The monthly ticket has none.
ALTER TABLE blue_moon.ticket_type
    ADD COLUMN vehicle_type VARCHAR(20) CHECK (vehicle_type IN ('CAR', 'MOTORBIKE')),
    ADD COLUMN trip_fee NUMERIC(18,0) CHECK (trip_fee >= 0);

-- A vehicle has at most one registration waiting or approved at a time.
CREATE UNIQUE INDEX uq_registration_active_vehicle ON blue_moon.parking_registration(vehicle_id)
    WHERE status IN ('PENDING', 'APPROVED');

-- One monthly pass per registration per month.
ALTER TABLE blue_moon.monthly_pass
    ADD CONSTRAINT uq_pass_registration_month UNIQUE (registration_id, valid_from);

COMMIT;