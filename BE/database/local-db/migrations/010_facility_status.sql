BEGIN;

SET LOCAL search_path TO pg_catalog, public;

ALTER TABLE blue_moon.facility
    ADD CONSTRAINT facility_status_check
        CHECK (current_status IN ('OPERATIONAL', 'MAINTENANCE', 'BROKEN', 'OUT_OF_SERVICE')),
    ADD CONSTRAINT facility_type_check
        CHECK (facility_type IN ('ELEVATOR', 'WATER_PUMP', 'GENERATOR', 'FIRE_SAFETY', 'CAMERA', 'LIGHTING', 'OTHER'));

ALTER TABLE blue_moon.facility_status_history
    ADD CONSTRAINT facility_history_status_check
        CHECK (new_status IN ('OPERATIONAL', 'MAINTENANCE', 'BROKEN', 'OUT_OF_SERVICE')
            AND (previous_status IS NULL OR previous_status IN ('OPERATIONAL', 'MAINTENANCE', 'BROKEN', 'OUT_OF_SERVICE')));

-- The current status only changes through a history row, and a history row
-- must start from the status the facility has now. Two updates made from the
-- same stale status cannot both be recorded.
CREATE FUNCTION blue_moon.apply_facility_status() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    current_value VARCHAR(50);
BEGIN
    SELECT current_status INTO current_value
    FROM blue_moon.facility WHERE facility_id = NEW.facility_id FOR UPDATE;

    IF NEW.previous_status IS NULL THEN
        IF EXISTS (SELECT 1 FROM blue_moon.facility_status_history WHERE facility_id = NEW.facility_id) THEN
            RAISE EXCEPTION 'facility % already has history', NEW.facility_id USING ERRCODE = 'check_violation';
        END IF;
    ELSIF NEW.previous_status <> current_value THEN
        RAISE EXCEPTION 'facility % is %, not %', NEW.facility_id, current_value, NEW.previous_status
            USING ERRCODE = 'check_violation';
    END IF;

    UPDATE blue_moon.facility SET current_status = NEW.new_status WHERE facility_id = NEW.facility_id;
    RETURN NEW;
END;
$$;

CREATE TRIGGER facility_status_history_apply
    BEFORE INSERT ON blue_moon.facility_status_history
    FOR EACH ROW EXECUTE FUNCTION blue_moon.apply_facility_status();

COMMIT;
