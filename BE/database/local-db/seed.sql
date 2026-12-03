BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO role (role_code, role_name)
VALUES ('ADMIN', 'Ban quản lý'), ('HOMEOWNER', 'Chủ nhà')
ON CONFLICT (role_code) DO NOTHING;

-- Mật khẩu fixture local. Database chỉ lưu bcrypt hash.
INSERT INTO user_account (role_id, username, display_name, email, status, password_hash)
SELECT r.role_id, fixture.username, fixture.display_name, fixture.email, fixture.status,
       public.crypt('BlueMoonLocal!2026', public.gen_salt('bf', 10))
FROM (VALUES
    ('ADMIN', 'admin', 'Admin mẫu', 'admin@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'hung', 'Hùng', 'hung@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'lan', 'Lan', 'lan@blue-moon.test', 'ACTIVE'),
    ('HOMEOWNER', 'locked', 'Chủ nhà bị khóa', 'locked@blue-moon.test', 'LOCKED')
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

COMMIT;
