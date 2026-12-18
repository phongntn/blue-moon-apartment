BEGIN;

INSERT INTO blue_moon.fee_type (fee_code, fee_name, description)
VALUES ('PARKING_MONTHLY', 'Phí vé tháng gửi xe', 'Phí gửi xe theo vé tháng trên hóa đơn căn hộ.');

COMMIT;
