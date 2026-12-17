-- Disposable database only. These events are simulated.
BEGIN;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO facility (facility_code, facility_name, facility_type, location_description, current_status)
VALUES ('DEMO-FIRE-101', '[MÔ PHỎNG] Điểm báo cháy tầng 1', 'FIRE_SAFETY', 'Sảnh tầng 1', 'OPERATIONAL')
ON CONFLICT (facility_code) DO NOTHING;

INSERT INTO facility_status_history (facility_id, recorded_by_account_id, new_status, note)
SELECT f.facility_id, u.account_id, 'OPERATIONAL', 'Thiết bị mẫu'
FROM facility f CROSS JOIN user_account u
WHERE f.facility_code = 'DEMO-FIRE-101' AND u.username = 'admin'
  AND NOT EXISTS (SELECT 1 FROM facility_status_history h WHERE h.facility_id = f.facility_id);

INSERT INTO fire_alert_event
    (event_reference, source_type, source_reference, location_description, detected_at, is_simulated)
VALUES
    ('P1-SIM-OPEN', 'DEMO', 'DEMO-FIRE-101', 'Sảnh tầng 1', now(), true),
    ('P1-SIM-CLOSED', 'DEMO', 'DEMO-FIRE-101', 'Sảnh tầng 1', now(), true),
    ('P1-SIM-UNKNOWN', 'DEMO', 'DEMO-UNMAPPED', 'Nguồn thử chưa ánh xạ', now(), true)
ON CONFLICT (event_reference) DO NOTHING;

INSERT INTO alert (fire_event_id, alert_type, title, message, severity, resolved_at)
SELECT f.fire_event_id, 'FIRE', '[MÔ PHỎNG] ' || f.event_reference, 'Dữ liệu kiểm thử bản đồ',
       'CRITICAL', CASE WHEN f.event_reference = 'P1-SIM-CLOSED' THEN now() END
FROM fire_alert_event f
WHERE f.event_reference IN ('P1-SIM-OPEN', 'P1-SIM-CLOSED', 'P1-SIM-UNKNOWN')
  AND NOT EXISTS (SELECT 1 FROM alert a WHERE a.fire_event_id = f.fire_event_id);

COMMIT;
