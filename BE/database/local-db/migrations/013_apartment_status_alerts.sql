BEGIN;

CREATE FUNCTION blue_moon.apply_apartment_status() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE
    current_value varchar(30);
BEGIN
    SELECT CASE NEW.change_type
        WHEN 'SALE_STATUS' THEN sale_status
        WHEN 'HANDOVER_STATUS' THEN handover_status
    END
    INTO current_value
    FROM blue_moon.apartment
    WHERE apartment_id = NEW.apartment_id
    FOR NO KEY UPDATE;

    IF NOT FOUND THEN
        RETURN NEW; -- FK hiện có xử lý apartment_id không tồn tại.
    END IF;

    IF NEW.previous_status IS DISTINCT FROM current_value THEN
        RAISE EXCEPTION 'apartment % current status is %',
            NEW.apartment_id, current_value
            USING ERRCODE = 'check_violation',
                  CONSTRAINT = 'apartment_history_previous_status_check';
    END IF;

    IF NEW.change_type = 'SALE_STATUS' THEN
        UPDATE blue_moon.apartment
        SET sale_status = NEW.new_status
        WHERE apartment_id = NEW.apartment_id;
    ELSIF NEW.change_type = 'HANDOVER_STATUS' THEN
        UPDATE blue_moon.apartment
        SET handover_status = NEW.new_status
        WHERE apartment_id = NEW.apartment_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER apartment_status_history_apply
    AFTER INSERT ON blue_moon.apartment_status_history
    FOR EACH ROW EXECUTE FUNCTION blue_moon.apply_apartment_status();

CREATE UNIQUE INDEX uq_alert_payment_due_invoice
    ON blue_moon.alert (invoice_id)
    WHERE alert_type = 'PAYMENT_DUE';

COMMIT;
