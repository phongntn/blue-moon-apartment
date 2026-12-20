-- Dữ liệu minh họa cho một PostgreSQL local riêng, chạy sau seed.sql.
BEGIN;
SET LOCAL search_path TO blue_moon, public;

-- Đổi mã trên các dòng hiện có để giữ nguyên ID và liên kết cư trú.
DO $normalize_map_rooms$
DECLARE
    old_ids bigint[];
BEGIN
    SELECT ARRAY(
        SELECT apartment_id FROM apartment
        WHERE floor_number BETWEEN 6 AND 9
          AND apartment_number ~ ('^A' || floor_number || '(0[1-9]|1[0-8])$')
        ORDER BY apartment_id
        FOR UPDATE
    ) INTO old_ids;

    -- Mã hóa đơn thường kỳ chứa mã căn. Giữ các mã đã phát hành trong dữ liệu demo có hóa đơn.
    IF EXISTS (SELECT 1 FROM invoice WHERE apartment_id = ANY(old_ids)) THEN
        RAISE EXCEPTION 'Existing map apartments have invoices. Review invoice numbering before reseeding.';
    END IF;

    UPDATE apartment
    SET apartment_number = 'A0' || substr(apartment_number, 2)
    WHERE apartment_id = ANY(old_ids);
END
$normalize_map_rooms$;

WITH units AS (
    SELECT floor_number, slot, 'A' || lpad(floor_number::text, 2, '0') || lpad(slot::text, 2, '0') AS code,
           (ARRAY[96.8,69.9,69.9,61.7,61.7,69.9,69.9,96.8,96.8,
                  69.9,69.9,61.7,61.7,69.9,69.9,96.8,69.2,69.2])[slot] AS area,
           ((slot + floor_number - 6) % 3 <> 2 OR (floor_number = 25 AND slot = 1)) AS owned
    FROM generate_series(6, 25) AS floors(floor_number)
    CROSS JOIN generate_series(1, 18) AS slots(slot)
), added AS (
    INSERT INTO apartment (apartment_number, floor_number, area, sale_status, handover_status)
    SELECT code, floor_number, area, CASE WHEN owned THEN 'SOLD' ELSE 'UNSOLD' END,
           CASE WHEN owned THEN 'HANDED_OVER' ELSE 'NOT_HANDED_OVER' END
    FROM units ON CONFLICT (apartment_number) DO NOTHING
    RETURNING apartment_id, apartment_number
)
INSERT INTO ownership_assignment (
    apartment_id, homeowner_account_id, created_by_account_id, effective_from, assignment_reason
)
SELECT a.apartment_id, owner.account_id, admin.account_id, TIMESTAMPTZ '2025-01-01 00:00:00+07', 'Dữ liệu A5 local'
FROM added a
JOIN units u ON u.code = a.apartment_number AND u.owned
JOIN user_account owner ON owner.username = 'hung'
JOIN user_account admin ON admin.username = 'admin';

WITH people (code, full_name, unit, kind) AS (VALUES
    ('A5-RES-01', 'Nguyễn Minh An', 'A0601', 'PERMANENT'),
    ('A5-RES-02', 'Phạm Ngọc Hân', 'A0601', 'PERMANENT'),
    ('A5-RES-03', 'Lê Hoàng Nam', 'A0603', 'PERMANENT'),
    ('A5-RES-04', 'Lê Minh Tú', 'A0603', 'PERMANENT'),
    ('A5-RES-05', 'Mai Phương Linh', 'A0603', 'PERMANENT'),
    ('A5-RES-06', 'Nguyễn Gia Hân', 'A0603', 'TEMPORARY'),
    ('A5-RES-07', 'Vũ Quỳnh Anh', 'A2501', 'PERMANENT')
), added AS (
    INSERT INTO resident (full_name, identity_number)
    SELECT full_name, code FROM people ON CONFLICT (identity_number) DO NOTHING
    RETURNING resident_id, identity_number
)
INSERT INTO residency (resident_id, apartment_id, move_in_date, residency_type)
SELECT added.resident_id, a.apartment_id, DATE '2025-01-01', p.kind
FROM added JOIN people p ON p.code = added.identity_number
JOIN apartment a ON a.apartment_number = p.unit;

INSERT INTO utility_reading (
    apartment_id, recorded_by_account_id, utility_type, billing_period, previous_reading, current_reading
)
SELECT a.apartment_id, admin.account_id, m.kind,
       date_trunc('month', current_date)::date, m.previous, m.current_value
FROM (VALUES
    ('A0601', 'ELECTRICITY', 1110, 1220), ('A0601', 'WATER', 79, 92),
    ('A0603', 'ELECTRICITY', 1154, 1278.500), ('A0603', 'WATER', 89, 102.250),
    ('A2501', 'ELECTRICITY', 1756, 1833), ('A2501', 'WATER', 163, 168)
) AS m(unit, kind, previous, current_value)
JOIN apartment a ON a.apartment_number = m.unit
JOIN user_account admin ON admin.username = 'admin'
ON CONFLICT (apartment_id, utility_type, billing_period) DO NOTHING;

WITH devices AS (
    SELECT 'ELV-' || lpad(slot::text, 2, '0') AS code, 'Thang máy số ' || slot AS name,
           'ELEVATOR' AS kind, CASE WHEN slot <= 3 THEN 'Lõi thang phía Tây' ELSE 'Lõi thang phía Đông' END AS location,
           CASE WHEN slot = 3 THEN 'MAINTENANCE' ELSE 'OPERATIONAL' END AS status
    FROM generate_series(1, 6) AS slots(slot)
    UNION ALL
    SELECT (CASE WHEN kind = 'CAMERA' THEN 'CAM-' ELSE 'BC-' END) ||
           lpad(floor_number::text, 2, '0') || '-' || lpad(slot::text, 2, '0'),
           label || ' ' || slot, kind, format('Hành lang tầng %s', floor_number),
           CASE WHEN kind = 'CAMERA' AND slot = 2 THEN 'BROKEN'
                WHEN kind = 'CAMERA' AND slot = 4 THEN 'OUT_OF_SERVICE'
                ELSE 'OPERATIONAL' END
    FROM generate_series(6, 25) AS floors(floor_number)
    CROSS JOIN (VALUES ('CAMERA', 'Camera', 5), ('FIRE_SAFETY', 'Chuông báo cháy', 4)) AS types(kind, label, n)
    CROSS JOIN LATERAL generate_series(1, types.n) AS slots(slot)
), added AS (
    INSERT INTO facility (facility_code, facility_name, facility_type, location_description, current_status, installed_on)
    SELECT code, name, kind, location, status, DATE '2024-06-01' FROM devices
    ON CONFLICT (facility_code) DO NOTHING
    RETURNING facility_id, current_status
)
INSERT INTO facility_status_history (facility_id, recorded_by_account_id, new_status, note)
SELECT added.facility_id, admin.account_id, added.current_status, 'Dữ liệu thiết bị A5 local'
FROM added JOIN user_account admin ON admin.username = 'admin';

WITH added AS (
    INSERT INTO fire_alert_event (
        event_reference, source_type, source_reference, location_description, detected_at, is_simulated
    ) VALUES ('A5-LOCAL-FIRE-01', 'FACILITY', 'BC-06-01', 'Hành lang Tây Bắc tầng 6', now(), TRUE)
    ON CONFLICT (event_reference) DO NOTHING
    RETURNING fire_event_id
)
INSERT INTO alert (fire_event_id, alert_type, title, message, severity)
SELECT fire_event_id, 'FIRE', 'Báo cháy mô phỏng', 'Sự kiện kiểm tra bản đồ A5', 'CRITICAL' FROM added;

COMMIT;
