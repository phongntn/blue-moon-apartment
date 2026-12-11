BEGIN;
SET LOCAL plpgsql.check_asserts = on;

DO $$
DECLARE
    v_apartment_id bigint;
    v_actor_id bigint;
    v_history_id bigint;
    v_previous_status text;
    v_invoice_id bigint;
    v_other_invoice_id bigint;
    v_alert_id bigint;
    v_constraint text;
BEGIN
    SELECT account_id INTO STRICT v_actor_id
    FROM blue_moon.user_account WHERE username = 'admin';

    INSERT INTO blue_moon.apartment (apartment_number, floor_number, area)
    VALUES ('DB04-' || left(gen_random_uuid()::text, 20), 1, 65)
    RETURNING apartment_id INTO v_apartment_id;

    INSERT INTO blue_moon.apartment_status_history
        (apartment_id, recorded_by_account_id, change_type, previous_status, new_status)
    VALUES (v_apartment_id, v_actor_id, 'SALE_STATUS', 'UNSOLD', 'SOLD')
    RETURNING history_id INTO v_history_id;

    ASSERT (SELECT sale_status = 'SOLD' AND handover_status = 'NOT_HANDED_OVER'
            FROM blue_moon.apartment WHERE apartment_id = v_apartment_id);

    FOREACH v_previous_status IN ARRAY ARRAY['UNSOLD', NULL] LOOP
        BEGIN
            INSERT INTO blue_moon.apartment_status_history
                (apartment_id, recorded_by_account_id, change_type, previous_status, new_status)
            VALUES (v_apartment_id, v_actor_id, 'SALE_STATUS', v_previous_status, 'UNSOLD');
            RAISE EXCEPTION 'Expected an incorrect previous status to fail';
        EXCEPTION WHEN check_violation THEN
            GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
            ASSERT v_constraint = 'apartment_history_previous_status_check';
        END;
    END LOOP;

    INSERT INTO blue_moon.apartment_status_history
        (history_id, apartment_id, recorded_by_account_id, change_type, previous_status, new_status)
    VALUES (v_history_id, v_apartment_id, v_actor_id, 'SALE_STATUS', 'SOLD', 'UNSOLD')
    ON CONFLICT (history_id) DO NOTHING;

    INSERT INTO blue_moon.apartment_status_history
        (apartment_id, recorded_by_account_id, change_type, previous_status, new_status)
    VALUES (v_apartment_id, v_actor_id, 'HANDOVER_STATUS', 'NOT_HANDED_OVER', 'HANDED_OVER');

    ASSERT (SELECT sale_status = 'SOLD' AND handover_status = 'HANDED_OVER'
            FROM blue_moon.apartment WHERE apartment_id = v_apartment_id);
    ASSERT (SELECT count(*) = 2 FROM blue_moon.apartment_status_history
            WHERE apartment_id = v_apartment_id);

    INSERT INTO blue_moon.invoice (apartment_id, invoice_number, billing_period, due_date)
    VALUES (v_apartment_id, 'DB04-A-' || v_apartment_id, DATE '2026-01-01', DATE '2026-01-20')
    RETURNING invoice_id INTO v_invoice_id;

    INSERT INTO blue_moon.alert (invoice_id, alert_type, title, message, severity)
    VALUES (v_invoice_id, 'PAYMENT_DUE', 'DB 04', 'Original alert', 'INFO')
    RETURNING alert_id INTO v_alert_id;

    INSERT INTO blue_moon.alert_recipient (alert_id, account_id)
    SELECT v_alert_id, account_id FROM blue_moon.user_account WHERE username IN ('hung', 'lan');
    ASSERT (SELECT count(*) = 2 FROM blue_moon.alert_recipient WHERE alert_id = v_alert_id);

    UPDATE blue_moon.alert SET resolved_at = triggered_at WHERE alert_id = v_alert_id;
    BEGIN
        INSERT INTO blue_moon.alert (invoice_id, alert_type, title, message, severity)
        VALUES (v_invoice_id, 'PAYMENT_DUE', 'DB 04', 'Duplicate alert', 'INFO');
        RAISE EXCEPTION 'Expected a duplicate payment alert to fail';
    EXCEPTION WHEN unique_violation THEN
        GET STACKED DIAGNOSTICS v_constraint = CONSTRAINT_NAME;
        ASSERT v_constraint = 'uq_alert_payment_due_invoice';
    END;

    INSERT INTO blue_moon.invoice (apartment_id, invoice_number, billing_period, due_date)
    VALUES (v_apartment_id, 'DB04-B-' || v_apartment_id, DATE '2026-02-01', DATE '2026-02-20')
    RETURNING invoice_id INTO v_other_invoice_id;

    INSERT INTO blue_moon.alert (invoice_id, alert_type, title, message, severity)
    VALUES (v_other_invoice_id, 'PAYMENT_DUE', 'DB 04', 'Another invoice', 'INFO');
END;
$$;

ROLLBACK;
