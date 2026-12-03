# Blue Moon Backend

Backend quản lý chung cư Blue Moon. Thư mục `BE/` là thư mục gốc của dự án Node.js. Mã Flutter nằm trong `FE/` ở cấp repository.

| Thư mục | Nội dung |
| --- | --- |
| `database/` | Schema, migration, seed và cấu hình PostgreSQL local |
| `src/` | Mã Express, gồm routes, controllers, services và repositories |
| `prisma/` | Prisma schema để tạo Prisma Client |
| `contracts/` | Đặc tả API giữa backend và frontend |
| `docs/` | Hướng dẫn và quyết định kỹ thuật của nhóm |

Sau khi clone repo, mở Docker rồi chạy từ thư mục gốc của repository. Image backend chuẩn bị Node.js 24, các gói npm và Prisma Client.

```bash
cd BE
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

Nếu muốn chạy Express trực tiếp bằng Node.js 24, ở trong `BE/`, bật PostgreSQL rồi cài gói npm:

```bash
docker compose -f database/local-db/compose.yaml up -d --wait db
npm ci
```

Nếu chưa có `.env` trong `BE/`, sao chép `.env.example` thành `.env` và điền `AUTH_JWT_SECRET` bằng chuỗi hex 64 ký tự, chẳng hạn từ `openssl rand -hex 32`. Cập nhật `DATABASE_URL` nếu cổng hoặc mật khẩu PostgreSQL local đã thay đổi. Sau đó chạy:

```bash
npx prisma generate
npm run typecheck
npm run dev
```
