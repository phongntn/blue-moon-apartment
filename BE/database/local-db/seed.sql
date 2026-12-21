BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO role (role_code, role_name)
VALUES ('ADMIN', 'Ban quản lý'), ('HOMEOWNER', 'Chủ nhà'), ('TECHNICIAN', 'Kỹ thuật viên'), ('GUARD', 'Bảo vệ')
ON CONFLICT (role_code) DO NOTHING;

-- 120 chủ nhà cho 20 tầng, mỗi tầng có 18 căn và 6 chủ nhà.
CREATE TEMP TABLE seed_homeowners ON COMMIT DROP AS
SELECT owner_number,
       CASE owner_number
           WHEN 1 THEN 'hung'
           WHEN 2 THEN 'lan'
           WHEN 3 THEN 'locked'
           ELSE 'chunha' || lpad(owner_number::text, 3, '0')
       END AS username,
       CASE owner_number
           WHEN 1 THEN 'Nguyễn Minh Hùng'
           WHEN 2 THEN 'Trần Ngọc Lan'
           WHEN 3 THEN 'Phạm Đức Minh'
           ELSE (ARRAY['Nguyễn','Trần','Lê','Phạm','Hoàng','Huỳnh','Phan','Vũ','Đặng','Bùi','Đỗ','Hồ'])[(owner_number - 1) / 10 + 1]
                || ' ' || (ARRAY['Văn Thành','Thị Mai','Minh Tuấn','Ngọc Anh','Quang Huy','Thanh Hà','Đức Long','Thu Trang','Gia Bảo','Phương Thảo'])[(owner_number - 1) % 10 + 1]
       END AS display_name,
       CASE WHEN owner_number = 3 THEN 'LOCKED' ELSE 'ACTIVE' END AS status,
       'A' || lpad((6 + (owner_number - 1) / 6)::text, 2, '0') ||
           lpad((CASE WHEN owner_number = 2 THEN 2 ELSE ((owner_number - 1) % 6) * 3 + 1 END)::text, 2, '0') AS apartment_code
FROM generate_series(1, 120) AS owners(owner_number);

-- Mật khẩu fixture local. Database chỉ lưu bcrypt hash.
WITH accounts (role_code, username, display_name, status) AS (
    VALUES ('ADMIN', 'admin', 'Admin mẫu', 'ACTIVE'),
           ('TECHNICIAN', 'kythuat', 'Kỹ thuật viên mẫu', 'ACTIVE'),
           ('GUARD', 'baove', 'Bảo vệ mẫu', 'ACTIVE')
    UNION ALL
    SELECT 'HOMEOWNER', username, display_name, status FROM seed_homeowners
)
INSERT INTO user_account (role_id, username, display_name, email, status, password_hash)
SELECT r.role_id, fixture.username, fixture.display_name, fixture.username || '@blue-moon.test', fixture.status,
       public.crypt('BlueMoonLocal!2026', public.gen_salt('bf', 10))
FROM accounts fixture
JOIN role r ON r.role_code = fixture.role_code
ON CONFLICT DO NOTHING;

-- Mã và diện tích căn khớp 18 vị trí trên bản đồ vận hành mỗi tầng.
-- Mỗi tầng có 6 căn đã bán, mỗi chủ sở hữu đúng một căn.
WITH units AS (
    SELECT floor_number, slot, 'A' || lpad(floor_number::text, 2, '0') || lpad(slot::text, 2, '0') AS code,
           (ARRAY[96.8,69.9,69.9,61.7,61.7,69.9,69.9,96.8,96.8,
                  69.9,69.9,61.7,61.7,69.9,69.9,96.8,69.2,69.2])[slot] AS area
    FROM generate_series(6, 25) AS floors(floor_number)
    CROSS JOIN generate_series(1, 18) AS slots(slot)
), added AS (
    INSERT INTO apartment (apartment_number, floor_number, area, bedroom_count, sale_status, handover_status)
    SELECT code, floor_number, area, CASE WHEN area >= 90 THEN 3 ELSE 2 END,
           CASE WHEN fixture.owner_number IS NULL THEN 'UNSOLD' ELSE 'SOLD' END,
           CASE WHEN fixture.owner_number IS NULL THEN 'NOT_HANDED_OVER' ELSE 'HANDED_OVER' END
    FROM units LEFT JOIN seed_homeowners fixture ON fixture.apartment_code = units.code
    ON CONFLICT (apartment_number) DO NOTHING
    RETURNING apartment_id, apartment_number
)
INSERT INTO ownership_assignment (
    apartment_id, homeowner_account_id, created_by_account_id, effective_from, assignment_reason
)
SELECT a.apartment_id, owner.account_id, manager.account_id,
       TIMESTAMPTZ '2025-01-01 00:00:00+07', 'Gán ban đầu từ dữ liệu local'
FROM added a
JOIN seed_homeowners fixture ON fixture.apartment_code = a.apartment_number
JOIN user_account owner ON owner.username = fixture.username
JOIN user_account manager ON manager.username = 'admin';

-- Hồ sơ thường trú của chủ nhà, dùng cùng họ tên và mã định danh mẫu riêng.
WITH added AS (
    INSERT INTO resident (full_name, identity_number)
    SELECT display_name, 'BM-OWNER-' || lpad(owner_number::text, 3, '0') FROM seed_homeowners
    ON CONFLICT (identity_number) DO NOTHING
    RETURNING resident_id, identity_number
)
INSERT INTO residency (resident_id, apartment_id, move_in_date, residency_type)
SELECT added.resident_id, a.apartment_id, DATE '2025-01-01', 'PERMANENT'
FROM added
JOIN seed_homeowners fixture ON added.identity_number = 'BM-OWNER-' || lpad(fixture.owner_number::text, 3, '0')
JOIN apartment a ON a.apartment_number = fixture.apartment_code;

WITH people (code, full_name, unit, kind) AS (VALUES
    ('LOCAL-A0601-RESIDENT', 'Cư dân mẫu A0601', 'A0601', 'TENANT'),
    ('A5-RES-01', 'Nguyễn Minh An', 'A0601', 'PERMANENT'),
    ('A5-RES-02', 'Phạm Ngọc Hân', 'A0601', 'PERMANENT'),
    ('A5-RES-03', 'Lê Hoàng Nam', 'A0602', 'PERMANENT'),
    ('A5-RES-04', 'Lê Minh Tú', 'A0602', 'PERMANENT'),
    ('A5-RES-05', 'Mai Phương Linh', 'A0602', 'PERMANENT'),
    ('A5-RES-06', 'Nguyễn Gia Hân', 'A0602', 'TEMPORARY'),
    ('A5-RES-07', 'Vũ Quỳnh Anh', 'A2501', 'PERMANENT')
), added AS (
    INSERT INTO resident (full_name, identity_number)
    SELECT full_name, code FROM people
    ON CONFLICT (identity_number) DO NOTHING
    RETURNING resident_id, identity_number
)
INSERT INTO residency (resident_id, apartment_id, move_in_date, residency_type)
SELECT added.resident_id, a.apartment_id, DATE '2025-01-01', p.kind
FROM added JOIN people p ON p.code = added.identity_number
JOIN apartment a ON a.apartment_number = p.unit;

INSERT INTO fee_type (fee_code, fee_name, description)
VALUES
    ('ELECTRICITY', 'Tiền điện', 'Tính theo kWh tiêu thụ trong kỳ'),
    ('WATER', 'Tiền nước', 'Tính theo m3 tiêu thụ trong kỳ'),
    ('MANAGEMENT', 'Phí quản lý', 'Tính theo diện tích căn hộ (m2) mỗi kỳ')
ON CONFLICT (fee_code) DO NOTHING;

-- Biểu phí mẫu đổi giá từ kỳ 2026-07. Dùng cho bộ tính tay trong docs/billing-dataset.md.
INSERT INTO fee_rate (fee_type_id, unit, unit_price, effective_from, effective_until)
SELECT ft.fee_type_id, fixture.unit, fixture.unit_price, fixture.effective_from, fixture.effective_until
FROM (VALUES
    ('ELECTRICITY', 'kWh', 3500.0000, DATE '2026-01-01', DATE '2026-07-01'),
    ('ELECTRICITY', 'kWh', 3800.0000, DATE '2026-07-01', NULL::date),
    ('WATER', 'm3', 15000.0000, DATE '2026-01-01', DATE '2026-07-01'),
    ('WATER', 'm3', 18000.0000, DATE '2026-07-01', NULL::date),
    ('MANAGEMENT', 'm2', 7000.0000, DATE '2026-01-01', NULL::date)
) AS fixture(fee_code, unit, unit_price, effective_from, effective_until)
JOIN fee_type ft ON ft.fee_code = fixture.fee_code
WHERE NOT EXISTS (SELECT 1 FROM fee_rate existing WHERE existing.fee_type_id = ft.fee_type_id);

INSERT INTO request_category (category_code, category_name, description)
VALUES
    ('MAINTENANCE', 'Sửa chữa, hỏng hóc', 'Điện, nước, thang máy, thiết bị trong căn hoặc khu chung'),
    ('HYGIENE', 'Vệ sinh', 'Rác, vệ sinh hành lang và khu chung'),
    ('SECURITY', 'An ninh, trật tự', 'Người lạ, tiếng ồn, gửi xe'),
    ('OTHER', 'Khác', NULL)
ON CONFLICT (category_code) DO NOTHING;

-- Chừa A0601 và A0602 cho Simulator và các ca tính hóa đơn các kỳ trước.
INSERT INTO utility_reading (
    apartment_id, recorded_by_account_id, utility_type, billing_period, previous_reading, current_reading
)
SELECT a.apartment_id, admin.account_id, m.kind,
       date_trunc('month', CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Ho_Chi_Minh')::date, m.previous, m.current_value
FROM (VALUES
    ('A0604', 'ELECTRICITY', 1110, 1220), ('A0604', 'WATER', 79, 92),
    ('A0605', 'ELECTRICITY', 1154, 1278.500), ('A0605', 'WATER', 89, 102.250),
    ('A2501', 'ELECTRICITY', 1756, 1833), ('A2501', 'WATER', 163, 168)
) AS m(unit, kind, previous, current_value)
JOIN apartment a ON a.apartment_number = m.unit
JOIN user_account admin ON admin.username = 'admin'
ON CONFLICT (apartment_id, utility_type, billing_period) DO NOTHING;

-- Sơ đồ mỗi tầng có 6 thang máy dùng chung, 5 camera và 4 chuông báo cháy.
WITH devices (code, name, kind, location, status) AS (
    SELECT 'ELV-' || lpad(slot::text, 2, '0'), 'Thang máy số ' || slot,
           'ELEVATOR', CASE WHEN slot <= 3 THEN 'Lõi thang phía Tây' ELSE 'Lõi thang phía Đông' END,
           CASE WHEN slot = 3 THEN 'MAINTENANCE' ELSE 'OPERATIONAL' END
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
    UNION ALL
    VALUES ('PUMP-01', 'Máy bơm nước sinh hoạt', 'WATER_PUMP', 'Tầng hầm B1, phòng kỹ thuật', 'OPERATIONAL'),
           ('GEN-01', 'Máy phát điện dự phòng', 'GENERATOR', 'Tầng hầm B1', 'OPERATIONAL'),
           ('FIRE-01', 'Hệ thống báo cháy', 'FIRE_SAFETY', 'Toàn tòa nhà', 'OPERATIONAL')
)
INSERT INTO facility (facility_code, facility_name, facility_type, location_description, current_status, installed_on)
SELECT code, name, kind, location, status, DATE '2024-06-01' FROM devices
ON CONFLICT (facility_code) DO NOTHING;

INSERT INTO facility_status_history (facility_id, recorded_by_account_id, previous_status, new_status, note)
SELECT f.facility_id, u.account_id, NULL, f.current_status, 'Nhập danh mục ban đầu'
FROM facility f
JOIN user_account u ON u.username = 'admin'
WHERE NOT EXISTS (SELECT 1 FROM facility_status_history h WHERE h.facility_id = f.facility_id);

WITH added AS (
    INSERT INTO fire_alert_event (
        event_reference, source_type, source_reference, location_description, detected_at, is_simulated
    ) VALUES ('A5-LOCAL-FIRE-01', 'FACILITY', 'BC-06-01', 'Hành lang Tây Bắc tầng 6', now(), TRUE)
    ON CONFLICT (event_reference) DO NOTHING
    RETURNING fire_event_id
)
INSERT INTO alert (fire_event_id, alert_type, title, message, severity)
SELECT fire_event_id, 'FIRE', 'Báo cháy mô phỏng', 'Sự kiện kiểm tra bản đồ A5', 'CRITICAL' FROM added;

-- Migration 015 đã tạo các ô theo đúng tọa độ trên sơ đồ B1, B2, B3.
-- Chọn các ô chẵn để lấp một nửa từng hầm (làm tròn xuống với hầm có số ô lẻ).
-- Biển số mẫu 30A-200.01 đến 30A-201.15, lưu dạng chuẩn hóa để API tra cứu.
CREATE TEMP TABLE seed_parking ON COMMIT DROP AS
WITH ranked_spaces AS (
    SELECT s.parking_space_id, s.parking_area_id, a.floor_label, s.space_code,
           row_number() OVER (PARTITION BY s.parking_area_id ORDER BY s.space_code) AS slot
    FROM parking_space s
    JOIN parking_area a USING (parking_area_id)
    WHERE a.area_code IN ('B1-CAR', 'B2-CAR', 'B3-CAR')
      AND a.status = 'ACTIVE' AND s.allowed_vehicle_type = 'CAR'
      AND s.operational_status = 'AVAILABLE' AND s.retired_at IS NULL
), numbered AS (
    SELECT parking_space_id, parking_area_id,
           row_number() OVER (ORDER BY floor_label, space_code) AS position
    FROM ranked_spaces
    WHERE slot % 2 = 0
)
SELECT *, '30A' || lpad((20000 + position)::text, 5, '0') AS license_plate,
       position % 3 <> 2 AS is_monthly, NULL::bigint AS vehicle_id
FROM numbered;

WITH added_vehicles AS (
    INSERT INTO vehicle (license_plate, vehicle_type)
    SELECT license_plate, 'CAR' FROM seed_parking
    ON CONFLICT (license_plate) DO NOTHING
    RETURNING vehicle_id, license_plate
)
UPDATE seed_parking p SET vehicle_id = v.vehicle_id
FROM added_vehicles v WHERE p.license_plate = v.license_plate;

-- Hai trong mỗi ba xe có vé tháng của kỳ hiện tại, gắn với căn của chủ nhà.
WITH monthly AS (
    SELECT vehicle_id, row_number() OVER (ORDER BY position) AS owner_number
    FROM seed_parking WHERE vehicle_id IS NOT NULL AND is_monthly
)
INSERT INTO parking_registration (apartment_id, vehicle_id, submitted_by_account_id,
    reviewed_by_account_id, requested_start_date, status, reviewed_at, review_note)
SELECT a.apartment_id, m.vehicle_id, owner.account_id, admin.account_id,
       date_trunc('month', now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date,
       'APPROVED', now(), 'Đăng ký vé tháng từ seed'
FROM monthly m JOIN seed_homeowners f USING (owner_number)
JOIN apartment a ON a.apartment_number = f.apartment_code
JOIN user_account owner ON owner.username = f.username
CROSS JOIN user_account admin WHERE admin.username = 'admin';

WITH month_period AS (
    SELECT date_trunc('month', now() AT TIME ZONE 'Asia/Ho_Chi_Minh') AS month_start
)
INSERT INTO monthly_pass (registration_id, pass_number, valid_from, valid_until)
SELECT r.registration_id, 'VT-' || to_char(m.month_start, 'YYYYMM') || '-' || lpad(r.registration_id::text, 6, '0'),
       m.month_start AT TIME ZONE 'Asia/Ho_Chi_Minh',
       (m.month_start + interval '1 month') AT TIME ZONE 'Asia/Ho_Chi_Minh'
FROM parking_registration r JOIN seed_parking p USING (vehicle_id) CROSS JOIN month_period m
WHERE p.is_monthly;

WITH sessions AS (
    INSERT INTO parking_session (vehicle_id, parking_area_id, ticket_type_id, monthly_pass_id, checked_in_by_account_id)
    SELECT p.vehicle_id, p.parking_area_id, t.ticket_type_id, pass.monthly_pass_id, guard.account_id
    FROM seed_parking p
    LEFT JOIN parking_registration r USING (vehicle_id)
    LEFT JOIN monthly_pass pass USING (registration_id)
    JOIN ticket_type t ON t.ticket_code = CASE WHEN pass.monthly_pass_id IS NULL THEN 'TRIP_CAR' ELSE 'MONTHLY' END
    JOIN user_account guard ON guard.username = 'baove'
    WHERE p.vehicle_id IS NOT NULL
    RETURNING parking_session_id, vehicle_id, entry_time
)
INSERT INTO parking_space_usage (parking_session_id, parking_space_id, occupied_from)
SELECT s.parking_session_id, p.parking_space_id, s.entry_time
FROM sessions s
JOIN seed_parking p USING (vehicle_id);

COMMIT;
