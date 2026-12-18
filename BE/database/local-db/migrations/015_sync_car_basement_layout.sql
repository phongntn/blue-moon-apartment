BEGIN;
SET LOCAL search_path TO blue_moon, public;

ALTER TABLE parking_space ADD COLUMN IF NOT EXISTS retired_at TIMESTAMPTZ;

-- Match BasementLayout in FE-Admin. These are the four rows in slot-code order.
CREATE TEMP TABLE basement_layout_slots ON COMMIT DROP AS
WITH floors (floor_label) AS (VALUES ('B1'), ('B2'), ('B3')),
rows AS (
    SELECT floor_label, r.*
    FROM floors CROSS JOIN LATERAL (VALUES
        (1,  0.5,  8.5, 16, 6, true,  false),
        (2, 5.75, 49.5, 25, 4, false, false),
        (3, 71.5, CASE WHEN floor_label = 'B3' THEN 14.5 ELSE 8.5 END,
            CASE WHEN floor_label = 'B3' THEN 13 ELSE 16 END, 6, true, true),
        (4, 11.5, 38.5, 21, 6, false, false)
    ) AS r (row_number, x, y, slot_count, post_interval, sideways, reversed)
), positions AS (
    SELECT floor_label, row_number, x, y, sideways, slot_index,
           CASE WHEN reversed THEN slot_count - 1 - slot_index ELSE slot_index END AS position_index,
           post_interval
    FROM rows CROSS JOIN LATERAL generate_series(0, slot_count - 1) AS slots(slot_index)
), numbered AS (
    SELECT floor_label, x, y, sideways,
           2.5 * position_index + 0.5 * (position_index / post_interval) AS offset_along,
           row_number() OVER (PARTITION BY floor_label ORDER BY row_number, slot_index) AS slot
    FROM positions
)
SELECT floor_label, 'C' || CASE WHEN slot < 10 THEN '0' ELSE '' END || slot AS space_code,
       round((x + CASE WHEN sideways THEN 0 ELSE offset_along END) * 900 / 77, 3) AS map_x,
       round((y + CASE WHEN sideways THEN offset_along ELSE 0 END) * (900 * 352 / 643.5) / 55, 3) AS map_y
FROM numbered;

INSERT INTO ticket_type (ticket_code, ticket_name, vehicle_type, trip_fee)
VALUES ('MONTHLY', 'Vé tháng', NULL, NULL), ('TRIP_CAR', 'Vé lượt ô tô', 'CAR', 30000)
ON CONFLICT (ticket_code) DO NOTHING;

INSERT INTO parking_area (area_code, area_name, floor_label, capacity, allowed_vehicle_type)
SELECT floor_label || '-CAR', 'Hầm ' || floor_label || ' - ô tô', floor_label, count(*)::integer, 'CAR'
FROM basement_layout_slots
GROUP BY floor_label
ON CONFLICT (area_code) DO UPDATE
SET floor_label = EXCLUDED.floor_label, capacity = EXCLUDED.capacity,
    allowed_vehicle_type = EXCLUDED.allowed_vehicle_type;

UPDATE parking_area
SET status = 'CLOSED'
WHERE area_code = 'B1-MOTO' AND status <> 'CLOSED';

INSERT INTO parking_space (parking_area_id, space_code, allowed_vehicle_type, map_x, map_y)
SELECT area.parking_area_id, slots.space_code, 'CAR', slots.map_x, slots.map_y
FROM basement_layout_slots slots
JOIN parking_area area ON area.area_code = slots.floor_label || '-CAR'
ON CONFLICT (parking_area_id, space_code) DO UPDATE
SET allowed_vehicle_type = EXCLUDED.allowed_vehicle_type,
    map_x = EXCLUDED.map_x, map_y = EXCLUDED.map_y, retired_at = NULL;

-- Keep the original keys for past visits and for cars still parked in retired spaces.
UPDATE parking_space space
SET retired_at = CURRENT_TIMESTAMP
FROM parking_area area
WHERE area.parking_area_id = space.parking_area_id
  AND area.area_code IN ('B1-CAR', 'B2-CAR', 'B3-CAR')
  AND space.allowed_vehicle_type = 'CAR'
  AND space.retired_at IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM basement_layout_slots slots
    WHERE slots.floor_label = area.floor_label AND slots.space_code = space.space_code
  );

CREATE OR REPLACE VIEW parking_space_status AS
SELECT s.parking_space_id, s.parking_area_id, s.space_code, s.allowed_vehicle_type,
       s.operational_status, s.map_x, s.map_y,
       CASE WHEN EXISTS (
           SELECT 1 FROM parking_space_usage u
           WHERE u.parking_space_id = s.parking_space_id AND u.released_at IS NULL
       ) THEN 'OCCUPIED' ELSE 'UNRECORDED_OCCUPANCY' END AS occupancy_status
FROM parking_space s
WHERE s.retired_at IS NULL;

COMMIT;
