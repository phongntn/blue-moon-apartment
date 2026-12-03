# Blue Moon

Ứng dụng quản lý chung cư Blue Moon. Ban quản lý và bảo vệ sử dụng ứng dụng desktop. Chủ nhà và kỹ thuật viên sử dụng ứng dụng mobile.

| Thư mục | Nội dung |
| --- | --- |
| `database/` | Schema, migration, seed và cấu hình PostgreSQL local |
| `apps/backend/` | Backend dùng chung cho hai ứng dụng |
| `apps/client/` | Project Flutter dùng chung cho desktop và mobile |
| `contracts/` | Đặc tả API giữa backend và frontend |
| `docs/` | Hướng dẫn và quyết định kỹ thuật của nhóm |

Sau khi clone repo, mở Docker và chạy lệnh này ở thư mục gốc để bật cả API và PostgreSQL. Node.js 24, các gói npm và Prisma Client được chuẩn bị trong image backend.

```bash
docker compose -f database/local-db/compose.yaml --profile app up --build -d --wait
```

- Kiểm tra hệ thống tại `http://127.0.0.1:3000/health`. Giá trị `database: "connected"` xác nhận backend truy vấn được PostgreSQL.
- Base URL cho Postman và Flutter desktop chạy cùng máy là `http://127.0.0.1:3000/api/v1`.
- PostgreSQL tạo schema và nạp dữ liệu mẫu khi volume còn trống. Xem [tài khoản demo và cấu hình cổng](database/local-db/README.md).
- Backend mặc định sinh khóa JWT khi khởi động. Đăng nhập lại sau khi container khởi động lại, hoặc đặt `AUTH_JWT_SECRET` trong `database/local-db/.env` để giữ khóa ổn định.
- Khi cổng `3000` đã được sử dụng, dừng backend đang chạy trên máy hoặc đổi `BLUE_MOON_API_PORT` trong `database/local-db/.env` và cập nhật Base URL.

Dừng cả hai service và giữ dữ liệu bằng lệnh sau:

```bash
docker compose -f database/local-db/compose.yaml --profile app down
```

Nếu muốn chạy Express trực tiếp trên máy, chỉ bật PostgreSQL:

```bash
cd database/local-db
docker compose up -d --wait
```

Flutter vẫn cần bộ công cụ theo nền tảng nếu thành viên muốn chạy hoặc build app từ mã nguồn.
