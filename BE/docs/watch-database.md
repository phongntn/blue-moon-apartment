# Xem database Blue Moon bằng PowerShell

[watch-database.ps1](../watch-database.ps1) dùng Prisma để đọc các bảng PostgreSQL trong schema `blue_moon`. Dữ liệu hiển thị ngay trong PowerShell và cập nhật tại chỗ khoảng mỗi giây khi có thay đổi. Script chỉ đọc database và không xuất dữ liệu ra tệp.

## Chuẩn bị

1. Mở Docker Desktop và đợi Docker khởi động.
2. Dùng môi trường local Blue Moon đã có volume PostgreSQL và image backend. Nếu chưa thiết lập, xem [hướng dẫn chạy backend và database](../README.md).
3. Mở Windows PowerShell 5.1 hoặc PowerShell 7 tại thư mục gốc `blue_moon`, nơi có thư mục `BE`.

## Xem dữ liệu

**Xem một bảng hoặc nhiều bảng theo tên**

```powershell
.\BE\watch-database.ps1 -Table apartment
.\BE\watch-database.ps1 -Table apartment,facility
```

**Xem các bảng có dữ liệu và số dòng của từng bảng**

```powershell
.\BE\watch-database.ps1 -Summary
```

Cột `table_name` là tên bảng và `record_count` là số dòng. Bảng trống được bỏ qua trong chế độ này.

**Xem một lần rồi thoát**

```powershell
.\BE\watch-database.ps1 -Table facility -Once
.\BE\watch-database.ps1 -Summary -Once
```

Chạy `.\BE\watch-database.ps1` không kèm tham số để xem chi tiết mọi bảng có dữ liệu. Trong chế độ theo dõi, dùng **↑ / ↓** hoặc **Page Up / Page Down** để cuộn, **Home / End** để về đầu hoặc cuối, và **Q** hoặc **Ctrl+C** để thoát. Có thể dùng `-IntervalSeconds 5` để truy vấn mỗi 5 giây.

## Theo dõi hóa đơn theo căn hộ

```powershell
.\BE\watch-database.ps1 -Billing -Apartment A0601 -Period 2026-12
.\BE\watch-database.ps1 -Billing -Apartment A0601 -Period 2026-11 -Once
```

Chế độ `-Billing` dùng cùng logic xem trước hóa đơn của backend. Nếu bỏ `-Apartment`, script chọn căn A0601. Nếu bỏ `-Period`, script chọn kỳ hiện tại theo giờ Việt Nam.

- `invoice_preview` hiển thị trạng thái, số hóa đơn dự kiến, tổng phí đã tính và ID hóa đơn nếu đã tồn tại. `READY` là đủ điều kiện phát hành, `MISSING_INPUTS` là thiếu dữ liệu, `ALREADY_EXISTS` là đã có hóa đơn trong kỳ, `NOTHING_TO_BILL` là chưa có khoản phí áp dụng.
- `missing_inputs` liệt kê các loại phí thiếu chỉ số (`READING_MISSING`) hoặc thiếu đơn giá (`RATE_MISSING`).
- `charges` hiển thị từng khoản phí, số lượng, đơn giá và thành tiền. Khi thiếu dữ liệu, tổng xem trước chỉ gồm những khoản đã tính được.

Các kết quả tự cập nhật khi admin bổ sung chỉ số, cấu hình biểu phí hoặc phát hành hóa đơn. Dùng `-Billing` riêng với `-Table` và `-Summary`.

## Chọn đúng database

Theo mặc định, script kết nối project `blue-moon-data-sim`, dùng chung database PostgreSQL tại cổng `55432` với FE, FE-Admin và Simulator kết nối API cổng `3000`. Nếu chạy cấu hình tương thích, cổng `55433` và API `3001` cũng trỏ vào cùng dữ liệu. Truyền `-Port` hoặc `-ComposeProject` khi cần xem database thử nghiệm của project khác.

Để chọn database theo cổng PostgreSQL đã cấu hình:

```powershell
.\BE\watch-database.ps1 -Port 55432 -Table parking_session,parking_space_usage,utility_reading
.\BE\watch-database.ps1 -Port 55433 -Summary
```

Để chọn một project Compose cụ thể, truyền tên qua `-ComposeProject`:

```powershell
.\BE\watch-database.ps1 -ComposeProject blue-moon-data-sim -Summary
```

Kiểm tra tên project và địa chỉ PostgreSQL trong dòng tiêu đề để biết mình đang xem database nào. Khi database đã dừng nhưng container Compose và volume vẫn còn, script có thể mở PostgreSQL tạm từ volume đó trên cổng đã chọn; container tạm tự dừng khi thoát. Muốn simulator tiếp tục gửi sự kiện, khởi động stack theo [hướng dẫn simulator](../../simulator/README.md).

Khi truyền `-ComposeProject`, tên project được ưu tiên và `-Port` chọn cổng cho container tạm nếu database của project đang dừng. Khi chỉ truyền `-Port` và không có project nào cấu hình cổng đó, script báo lỗi để tránh mở nhầm database.

## Khi gặp lỗi

| Thông báo | Cách kiểm tra |
| --- | --- |
| PowerShell không tìm thấy `.\BE\watch-database.ps1` | Kiểm tra thư mục hiện tại bằng `Get-Location`. Nếu đang ở `BE`, chạy `.\watch-database.ps1`. |
| `Could not find the existing Blue Moon database volume` | Kiểm tra Docker Desktop và tên `-ComposeProject`. Xem [cách khởi động PostgreSQL local](../database/local-db/README.md) nếu môi trường chưa được tạo. |
| `Unknown tables` | Dùng đúng tên bảng trong schema, ví dụ `apartment` hoặc `facility_status_history`. Chạy `-Summary -Once` để xem tên các bảng đang có dữ liệu. |
| Dữ liệu khác với màn hình `FE-Admin` | Đối chiếu địa chỉ trong tiêu đề với database của backend mà `FE-Admin` đang gọi. Dùng `-ComposeProject` để chọn rõ môi trường cần xem. |
