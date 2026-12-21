# Bộ dữ liệu tính tay cho chỉ số và biểu phí

Dùng bộ này để đối chiếu `charge.amount` mà API trả về với kết quả tính tay. Các ví dụ dựa trên biểu phí trong [seed](../database/local-db/seed.sql) và chỉ số ghi cho căn A0602 trên database vừa dựng.

## Quy tắc tính

- Lượng tiêu thụ = chỉ số mới − chỉ số cũ, giữ 3 chữ số thập phân.
- Mỗi kỳ là một tháng, ghi dạng `YYYY-MM`. Kỳ dùng đơn giá có hiệu lực vào ngày 1 của kỳ, tức đơn giá có `effectiveFrom ≤ ngày 1` và `effectiveUntil` trống hoặc sau ngày 1.
- Đơn giá chỉ đổi vào ngày 1 của tháng, nên mỗi kỳ có đúng một đơn giá.
- Thành tiền = lượng tiêu thụ × đơn giá, làm tròn đến đồng. Phần lẻ từ 0,5 trở lên làm tròn lên, dưới 0,5 bỏ đi. Backend tính bằng số thập phân chính xác, không qua số thực.

## Biểu phí mẫu

| Loại phí | Đơn vị | Đơn giá | Hiệu lực |
| --- | --- | --- | --- |
| Tiền điện | kWh | 3.500 | 2026-01-01 đến trước 2026-07-01 |
| Tiền điện | kWh | 3.800 | Từ 2026-07-01 |
| Tiền nước | m3 | 15.000 | 2026-01-01 đến trước 2026-07-01 |
| Tiền nước | m3 | 18.000 | Từ 2026-07-01 |

## Kết quả mong đợi

Nhập theo thứ tự từ trên xuống bằng `POST /apartments/{id của A0602}/utility-readings`. Chỉ gửi `previousReading` ở dòng có giá trị trong cột đó. Các dòng còn lại để backend tự lấy chỉ số mới của kỳ trước.

| # | Loại | Kỳ | Chỉ số cũ gửi lên | Chỉ số mới | Tiêu thụ | Đơn giá | Phép tính | Thành tiền | Trường hợp |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | ELECTRICITY | 2026-05 | 1000 | 1250 | 250.000 | 3.500 | 250 × 3.500 | **875000** | Lần ghi đầu |
| 2 | ELECTRICITY | 2026-06 | | 1430.5 | 180.500 | 3.500 | 180,5 × 3.500 | **631750** | Kỳ cuối của giá cũ |
| 3 | ELECTRICITY | 2026-07 | | 1610.5 | 180.000 | 3.800 | 180 × 3.800 | **684000** | Kỳ đầu của giá mới |
| 4 | ELECTRICITY | 2026-08 | | 1700.777 | 90.277 | 3.800 | 90,277 × 3.800 = 343.052,6 | **343053** | Làm tròn lên |
| 5 | ELECTRICITY | 2026-09 | | 1700.9 | 0.123 | 3.800 | 0,123 × 3.800 = 467,4 | **467** | Làm tròn xuống |
| 6 | WATER | 2026-06 | 50 | 62.345 | 12.345 | 15.000 | 12,345 × 15.000 | **185175** | Lần ghi đầu, giá cũ |
| 7 | WATER | 2026-07 | | 62.345 | 0.000 | 18.000 | 0 × 18.000 | **0** | Tiêu thụ bằng 0, đúng mốc đổi giá |
| 8 | WATER | 2026-08 | | 70.678 | 8.333 | 18.000 | 8,333 × 18.000 | **149994** | Giá mới |

Dòng 2 và 3 nằm hai bên mốc đổi giá 2026-07-01. Kỳ 2026-06 vẫn dùng 3.500, kỳ 2026-07 dùng 3.800.

Sau khi nhập, `GET /apartments/{id của A0602}/utility-readings` trả 8 dòng có cùng `consumption`, `charge.unitPrice` và `charge.amount` như bảng.

## Hóa đơn kỳ 2026-07 của A0602

Phí quản lý mẫu là 7.000 đồng/m2 từ 2026-01-01. A0602 rộng 69,90 m2. Sau khi nhập dòng 1–3 và 6–7 ở trên, bản xem trước và hóa đơn phát hành của kỳ 2026-07 phải có:

| Dòng | Số lượng | Đơn giá | Thành tiền |
| --- | --- | --- | --- |
| Phí quản lý | 69.900 m2 | 7.000 | 489300 |
| Tiền điện | 180.000 kWh | 3.800 | 684000 |
| Tiền nước | 0.000 m3 | 18.000 | 0 |
| **Tổng** | | | **1173300** |
