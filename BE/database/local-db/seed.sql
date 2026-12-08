BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO role (role_code, role_name)
VALUES ('ADMIN', 'Ban quản lý'), ('HOMEOWNER', 'Chủ nhà'), ('TECHNICIAN', 'Kỹ thuật viên'), ('GUARD', 'Bảo vệ')
ON CONFLICT (role_code) DO NOTHING;

-- Mật khẩu fixture local. Database chỉ lưu bcrypt hash.
INSERT INTO user_account (role_id, username, display_name, email, status, password_hash)
SELECT r.role_id, fixture.username, fixture.display_name, fixture.email, fixture.status,
       public.crypt('BlueMoonLocal!2026', public.gen_salt('bf', 10))
FROM (VALUES
    ('ADMIN', 'admin', 'Admin mẫu', 'admin@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'hung', 'Hùng', 'hung@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'lan', 'Lan', 'lan@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'locked', 'Chủ nhà bị khóa', 'locked@blue-moon.test', 'LOCKED'),
    ('TECHNICIAN', 'kythuat', 'Kỹ thuật viên mẫu', 'kythuat@blue-moon.test', 'ACTIVE'),
    ('GUARD', 'baove', 'Bảo vệ mẫu', 'baove@blue-moon.test', 'ACTIVE')
) AS fixture(role_code, username, display_name, email, status)
JOIN role r ON r.role_code = fixture.role_code
ON CONFLICT DO NOTHING;

INSERT INTO apartment (apartment_number, floor_number, area, bedroom_count, sale_status, handover_status)
VALUES
    ('A101', 1, 72.00, 2, 'SOLD', 'HANDED_OVER'),
    ('A102', 1, 65.00, 2, 'SOLD', 'HANDED_OVER'),
    ('A103', 1, 58.00, 1, 'SOLD', 'HANDED_OVER')
ON CONFLICT (apartment_number) DO NOTHING;

INSERT INTO ownership_assignment (
    apartment_id, homeowner_account_id, created_by_account_id, effective_from, assignment_reason
)
SELECT a.apartment_id, owner.account_id, manager.account_id,
       TIMESTAMPTZ '2025-01-01 00:00:00+07', 'Gán ban đầu từ dữ liệu local'
FROM apartment a
JOIN user_account owner ON owner.email = 'hung@blue-moon.test'
JOIN user_account manager ON manager.email = 'admin@blue-moon.test'
WHERE a.apartment_number IN ('A101', 'A102')
  AND NOT EXISTS (
      SELECT 1 FROM ownership_assignment existing
      WHERE existing.apartment_id = a.apartment_id
  );

INSERT INTO resident (full_name, identity_number)
VALUES ('Cư dân mẫu A101', 'LOCAL-A101-RESIDENT')
ON CONFLICT (identity_number) DO NOTHING;

INSERT INTO residency (resident_id, apartment_id, move_in_date, residency_type)
SELECT r.resident_id, a.apartment_id, DATE '2025-01-01', 'TENANT'
FROM resident r
JOIN apartment a ON a.apartment_number = 'A101'
WHERE r.identity_number = 'LOCAL-A101-RESIDENT'
  AND NOT EXISTS (
      SELECT 1 FROM residency existing WHERE existing.resident_id = r.resident_id
  );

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

-- Thiết bị mẫu. Trạng thái hiện tại được trigger ghi theo dòng lịch sử đầu tiên.
INSERT INTO facility (facility_code, facility_name, facility_type, location_description, current_status, installed_on)
VALUES
    ('ELV-01', 'Thang máy số 1', 'ELEVATOR', 'Sảnh chính, tầng 1', 'OPERATIONAL', DATE '2024-06-01'),
    ('ELV-02', 'Thang máy số 2', 'ELEVATOR', 'Sảnh chính, tầng 1', 'OPERATIONAL', DATE '2024-06-01'),
    ('PUMP-01', 'Máy bơm nước sinh hoạt', 'WATER_PUMP', 'Tầng hầm B1, phòng kỹ thuật', 'OPERATIONAL', DATE '2024-05-15'),
    ('GEN-01', 'Máy phát điện dự phòng', 'GENERATOR', 'Tầng hầm B1', 'OPERATIONAL', DATE '2024-05-15'),
    ('FIRE-01', 'Hệ thống báo cháy', 'FIRE_SAFETY', 'Toàn tòa nhà', 'OPERATIONAL', DATE '2024-05-20')
ON CONFLICT (facility_code) DO NOTHING;

INSERT INTO facility_status_history (facility_id, recorded_by_account_id, previous_status, new_status, note)
SELECT f.facility_id, u.account_id, NULL, 'OPERATIONAL', 'Nhập danh mục ban đầu'
FROM facility f
JOIN user_account u ON u.username = 'admin'
WHERE NOT EXISTS (SELECT 1 FROM facility_status_history h WHERE h.facility_id = f.facility_id);

-- Gửi xe: loại vé, khu và ô đỗ mẫu. Khu ô tô chỉ có 2 chỗ để dễ thử trường hợp đầy.
INSERT INTO ticket_type (ticket_code, ticket_name, vehicle_type, trip_fee)
VALUES
    ('MONTHLY', 'Vé tháng', NULL, NULL),
    ('TRIP_CAR', 'Vé lượt ô tô', 'CAR', 30000),
    ('TRIP_MOTORBIKE', 'Vé lượt xe máy', 'MOTORBIKE', 5000)
ON CONFLICT (ticket_code) DO NOTHING;

INSERT INTO parking_area (area_code, area_name, floor_label, capacity, allowed_vehicle_type)
VALUES
    ('B1-CAR', 'Hầm B1 - ô tô', 'B1', 2, 'CAR'),
    ('B1-MOTO', 'Hầm B1 - xe máy', 'B1', 50, 'MOTORBIKE')
ON CONFLICT (area_code) DO NOTHING;

INSERT INTO parking_space (parking_area_id, space_code, allowed_vehicle_type, map_x, map_y)
SELECT a.parking_area_id, fixture.space_code, 'CAR', fixture.map_x, fixture.map_y
FROM (VALUES ('C01', 0, 0), ('C02', 5, 0)) AS fixture(space_code, map_x, map_y)
JOIN parking_area a ON a.area_code = 'B1-CAR'
ON CONFLICT (parking_area_id, space_code) DO NOTHING;

COMMIT;
