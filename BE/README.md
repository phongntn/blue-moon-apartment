# Blue Moon Backend

API quản lý chung cư Blue Moon dùng Express, TypeScript, Prisma và PostgreSQL. Mở `BE/` để làm việc với backend.

## Chạy nhanh bằng Docker

Cách này chỉ cần Docker đang chạy và lệnh `docker compose` hoạt động. Image đã chuẩn bị Node.js 24, các gói npm và Prisma Client. Từ thư mục gốc `blue-moon-apartment`, chạy hai lệnh sau.

```bash
cd BE
docker compose -f database/local-db/compose.yaml --profile app up --build -d --wait
```

Khi hai dịch vụ báo `Healthy`, kiểm tra kết nối giữa API và PostgreSQL. Các lệnh còn lại trong tài liệu chạy từ `BE/`.

```bash
curl -fsS http://127.0.0.1:3000/health
```

Phản hồi mong đợi là `{"status":"ok","database":"connected"}`. API nghiệp vụ dùng base URL `http://127.0.0.1:3000/api/v1`. PostgreSQL local nghe tại `127.0.0.1:55432`.

## Gọi API đầu tiên

Trong Postman, gửi `POST http://127.0.0.1:3000/api/v1/auth/login`. Chọn **Body → raw → JSON** và nhập tài khoản mẫu.

```json
{
  "username": "admin",
  "password": "BlueMoonLocal!2026"
}
```

Đăng nhập thành công trả `200 OK`. Lấy `data.accessToken` và dán vào **Authorization → Bearer Token** khi gửi `GET http://127.0.0.1:3000/api/v1/apartments`. `admin` thấy toàn bộ căn hộ. Với tài khoản chủ nhà `hung` và cùng mật khẩu mẫu, danh sách chỉ gồm các căn đang được gán cho Hùng.

PostgreSQL nạp tài khoản và dữ liệu mẫu khi volume còn trống. Nếu container backend khởi động lại với khóa JWT tự sinh, hãy đăng nhập lại để lấy token mới. Xem [tài khoản mẫu](database/local-db/README.md#dữ-liệu-mẫu) và [đặc tả API](contracts/openapi.yaml) để thử thêm.

## Xem log và dừng dịch vụ

```bash
docker compose -f database/local-db/compose.yaml --profile app ps
docker compose -f database/local-db/compose.yaml --profile app logs --tail=100 db backend
docker compose -f database/local-db/compose.yaml --profile app down
```

Lệnh `down` dừng container và giữ volume PostgreSQL.

Nếu cổng `3000` hoặc `55432` đã có ứng dụng khác dùng, sao chép `database/local-db/.env.example` thành `database/local-db/.env` nếu chưa có. Sửa `BLUE_MOON_API_PORT` hoặc `BLUE_MOON_DB_PORT` tương ứng và chạy với file cấu hình đó. Dùng cổng API mới trong Postman và khi gọi `/health`.

```bash
docker compose --env-file database/local-db/.env -f database/local-db/compose.yaml --profile app up --build -d --wait
```

Trong file cấu hình Compose này, cậu có thể điền `AUTH_JWT_SECRET` gồm 64 ký tự hex để giữ khóa ký token giữa các lần khởi động.

## Chạy backend trực tiếp khi sửa mã

Cài Node.js 24, npm và OpenSSL. Dùng Docker cho PostgreSQL. Nếu đang chạy cả stack Docker ở cổng mặc định, dừng container `backend` trước khi chạy Express trên cùng cổng.

```bash
docker compose -f database/local-db/compose.yaml --profile app stop backend
docker compose -f database/local-db/compose.yaml up -d --wait db
npm ci
```

Nếu chưa có `BE/.env`, sao chép `BE/.env.example` thành `BE/.env`. Chạy `openssl rand -hex 32` rồi điền kết quả vào `AUTH_JWT_SECRET`. Cập nhật `DATABASE_URL` nếu cổng hoặc mật khẩu PostgreSQL local đã đổi. Sau đó tạo Prisma Client và khởi động API.

```bash
npx prisma generate
npm run typecheck
npm run dev
```

`npm run dev` tự khởi động lại server khi sửa mã. Nhấn `Ctrl+C` để dừng server. Nếu vừa đổi Prisma schema hoặc mới pull thay đổi liên quan, chạy lại `npx prisma generate` trước khi chạy server.

## Nơi tìm mã

| Đường dẫn | Nội dung |
| --- | --- |
| [`src/`](src/) | Routes, controllers, services và repositories của Express |
| [`prisma/schema.prisma`](prisma/schema.prisma) | Prisma schema |
| [`database/`](database/) | SQL, migration, seed và Docker Compose cho PostgreSQL local |
| [`contracts/openapi.yaml`](contracts/openapi.yaml) | Đường dẫn, request và response của API |
| [`docs/`](docs/README.md) | Kiến trúc backend, hướng dẫn tích hợp API, database và các ca kiểm tra |
