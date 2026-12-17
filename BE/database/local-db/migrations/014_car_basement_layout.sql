BEGIN;
SET LOCAL search_path TO blue_moon, public;

INSERT INTO ticket_type (ticket_code, ticket_name, vehicle_type, trip_fee)
VALUES ('MONTHLY', 'Vé tháng', NULL, NULL), ('TRIP_CAR', 'Vé lượt ô tô', 'CAR', 30000)
ON CONFLICT (ticket_code) DO NOTHING;

INSERT INTO parking_area (area_code, area_name, floor_label, capacity, allowed_vehicle_type)
VALUES
    ('B1-CAR', 'Hầm B1 - ô tô', 'B1', 128, 'CAR'),
    ('B2-CAR', 'Hầm B2 - ô tô', 'B2', 128, 'CAR'),
    ('B3-CAR', 'Hầm B3 - ô tô', 'B3', 128, 'CAR')
ON CONFLICT (area_code) DO UPDATE
SET area_name = EXCLUDED.area_name, floor_label = EXCLUDED.floor_label,
    capacity = EXCLUDED.capacity, allowed_vehicle_type = EXCLUDED.allowed_vehicle_type;

UPDATE parking_area
SET status = 'CLOSED'
WHERE area_code = 'B1-MOTO' AND status <> 'CLOSED';

-- Tọa độ góc trên trái trên sơ đồ 900 × 652 của FE-Admin.
-- Mỗi dãy có 8 ô phía Tây và 8 ô phía Đông, hai cụm cách nhau bởi lối đi bộ.
WITH rows (row_index, map_y) AS (
    VALUES (0, 48), (1, 136), (2, 180), (3, 268),
           (4, 368), (5, 456), (6, 500), (7, 588)
), positions AS (
    SELECT 16 * row_index + column_index + 1 AS slot, map_y,
           CASE WHEN column_index < 8 THEN 111 ELSE 519 END + 34 * (column_index % 8) AS map_x
    FROM rows CROSS JOIN generate_series(0, 15) AS columns(column_index)
)
INSERT INTO parking_space (parking_area_id, space_code, allowed_vehicle_type, map_x, map_y)
SELECT area.parking_area_id,
       'C' || CASE WHEN slot < 10 THEN '0' ELSE '' END || slot,
       'CAR', map_x, map_y
FROM parking_area area CROSS JOIN positions
WHERE area.area_code IN ('B1-CAR', 'B2-CAR', 'B3-CAR')
ON CONFLICT (parking_area_id, space_code) DO UPDATE
SET allowed_vehicle_type = EXCLUDED.allowed_vehicle_type, map_x = EXCLUDED.map_x, map_y = EXCLUDED.map_y;

COMMIT;
