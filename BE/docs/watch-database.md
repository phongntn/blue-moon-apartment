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

## Chọn đúng database

Theo mặc định, script tìm Docker Compose project của backend Blue Moon đang mở cổng API `3000` và đọc volume PostgreSQL của project đó. Trong cấu hình local đang dùng cho `FE-Admin`, API cổng `3000` truy cập database mà PowerShell hiển thị là `127.0.0.1:55432`. Nếu script không xác định được backend duy nhất ở cổng `3000`, nó dùng project `blue-moon-db-local`.

Để chọn một project Compose cụ thể, truyền tên qua `-ComposeProject`:

```powershell
.\BE\watch-database.ps1 -ComposeProject blue-moon-db-local -Summary
```

Kiểm tra địa chỉ trong dòng tiêu đề để biết mình đang xem database nào. Tham số `-Port` chỉ chọn cổng PostgreSQL trên máy khi script cần khởi động container tạm từ volume đã có. Nếu database đã chạy, script dùng container hiện tại và hiển thị cổng của container đó.

## Khi gặp lỗi

| Thông báo | Cách kiểm tra |
| --- | --- |
| PowerShell không tìm thấy `.\BE\watch-database.ps1` | Kiểm tra thư mục hiện tại bằng `Get-Location`. Nếu đang ở `BE`, chạy `.\watch-database.ps1`. |
| `Could not find the existing Blue Moon database volume` | Kiểm tra Docker Desktop và tên `-ComposeProject`. Xem [cách khởi động PostgreSQL local](../database/local-db/README.md) nếu môi trường chưa được tạo. |
| `Unknown tables` | Dùng đúng tên bảng trong schema, ví dụ `apartment` hoặc `facility_status_history`. Chạy `-Summary -Once` để xem tên các bảng đang có dữ liệu. |
| Dữ liệu khác với màn hình `FE-Admin` | Đối chiếu địa chỉ trong tiêu đề với database của backend mà `FE-Admin` đang gọi. Dùng `-ComposeProject` để chọn rõ môi trường cần xem. |
