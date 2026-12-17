# Blue Moon Backend

API quản lý chung cư Blue Moon dùng Express, TypeScript, Prisma và PostgreSQL. Mở `BE/` để làm việc với backend.

## Chạy nhanh bằng Docker

Cài và mở Docker Desktop trên Windows hoặc macOS. Trên Windows, chọn chế độ Linux containers. Trên Linux, dùng Docker Engine có Compose. Image cài Node.js, tạo Prisma Client từ schema trong checkout và chạy typecheck khi build. Hai lệnh sau chạy được trong PowerShell và Bash từ thư mục gốc `blue-moon-apartment`.

```bash
cd BE
docker compose -f database/local-db/compose.yaml --profile app up --build -d --wait
```

Khi hai dịch vụ báo `Healthy`, kiểm tra kết nối giữa API và PostgreSQL. Các lệnh còn lại trong tài liệu chạy từ `BE/`. Trên Windows, dùng `Invoke-RestMethod http://127.0.0.1:3000/health` trong PowerShell. Trong Bash, dùng lệnh sau.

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

PostgreSQL nạp tài khoản và dữ liệu mẫu khi volume còn trống. Với volume đã dùng, xem [runbook PostgreSQL](database/local-db/README.md) để kiểm tra mốc schema. Nếu container backend khởi động lại với khóa JWT tự sinh, hãy đăng nhập lại để lấy token mới. Xem [tài khoản mẫu](database/local-db/README.md#dữ-liệu-mẫu) và [đặc tả API](contracts/openapi.yaml) để thử thêm.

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

Cài Node.js theo [`.nvmrc`](.nvmrc) để dùng cùng phiên bản giữa các máy. Dùng Docker cho PostgreSQL. Nếu đang chạy cả stack Docker ở cổng mặc định, dừng container `backend` trước khi chạy Express trên cùng cổng. Trong PowerShell trên Windows, dùng `npm.cmd` cho các lệnh npm trong phần này.

```bash
docker compose -f database/local-db/compose.yaml --profile app stop backend
docker compose -f database/local-db/compose.yaml up -d --wait db
npm ci
```

Nếu chưa có `BE/.env`, sao chép `BE/.env.example` thành `BE/.env`. Chạy `node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))"` rồi điền kết quả vào `AUTH_JWT_SECRET`. Cập nhật `DATABASE_URL` nếu cổng hoặc mật khẩu PostgreSQL local đã đổi. Sau đó tạo Prisma Client và khởi động API.

```bash
npm run prisma:generate
npm run typecheck
npm run dev
```

`npm run dev` tự khởi động lại server khi sửa mã. Nhấn `Ctrl+C` để dừng server. Nếu vừa đổi Prisma schema hoặc mới pull thay đổi liên quan, chạy lại `npm run prisma:generate` trước khi chạy server.

## Kiểm tra từ checkout sạch

Chạy từ `BE/` với Node.js trong `.nvmrc`. URL bên dưới chỉ để Prisma nạp cấu hình khi tạo client. Lệnh generate chạy được khi PostgreSQL chưa khởi động.

**Windows PowerShell**

```powershell
& {
  npm.cmd ci
  if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' }

  $previousDatabaseUrl = $env:DATABASE_URL
  try {
    $env:DATABASE_URL = 'postgresql://blue_moon_test@127.0.0.1/blue_moon_test'
    npm.cmd run prisma:generate
    if ($LASTEXITCODE -ne 0) { throw 'Prisma generate failed' }
  } finally {
    $env:DATABASE_URL = $previousDatabaseUrl
  }

  npm.cmd run typecheck
  if ($LASTEXITCODE -ne 0) { throw 'Typecheck failed' }
  docker build --no-cache -t blue-moon-backend:verify .
  if ($LASTEXITCODE -ne 0) { throw 'Docker build failed' }
}
```

**Bash trên Linux/macOS hoặc WSL**

```bash
npm ci
DATABASE_URL=postgresql://blue_moon_test@127.0.0.1/blue_moon_test npm run prisma:generate
npm run typecheck
docker build --no-cache -t blue-moon-backend:verify .
```

### Chạy hồi quy trên PostgreSQL riêng

Sau khi cài dependency và tạo Prisma Client như trên, chạy cả khối lệnh tương ứng với terminal từ `BE/`. Docker chọn cổng loopback còn trống. Khối lệnh đợi PostgreSQL sẵn sàng, thiết lập `TEST_DATABASE_URL`, áp schema và seed, rồi chạy hồi quy. Container thử tự dừng khi khối lệnh kết thúc.

**Windows PowerShell**

```powershell
& {
  $PSNativeCommandUseErrorActionPreference = $false
  $testContainer = docker run --rm -d -e POSTGRES_DB=blue_moon_test -e POSTGRES_USER=blue_moon_test -e POSTGRES_PASSWORD=blue_moon_test -p 127.0.0.1::5432 postgres:18.6
  if ($LASTEXITCODE -ne 0) { throw 'Could not start PostgreSQL test container' }

  $previousTestUrl = $env:TEST_DATABASE_URL
  try {
    $testBinding = docker port $testContainer 5432/tcp
    if ($LASTEXITCODE -ne 0) { throw 'Could not read PostgreSQL test port' }
    $env:TEST_DATABASE_URL = "postgresql://blue_moon_test:blue_moon_test@${testBinding}/blue_moon_test"

    for ($attempt = 1; $attempt -le 30; $attempt++) {
      docker exec $testContainer pg_isready -q -h 127.0.0.1 -U blue_moon_test -d blue_moon_test
      if ($LASTEXITCODE -eq 0) { break }
      Start-Sleep -Seconds 1
    }
    docker exec $testContainer pg_isready -h 127.0.0.1 -U blue_moon_test -d blue_moon_test
    if ($LASTEXITCODE -ne 0) { throw 'PostgreSQL test container is not ready' }

    npm.cmd run test:db:init
    if ($LASTEXITCODE -ne 0) { throw 'Test database setup failed' }
    npm.cmd test
    if ($LASTEXITCODE -ne 0) { throw 'Backend regression tests failed' }
  } finally {
    $env:TEST_DATABASE_URL = $previousTestUrl
    docker stop $testContainer | Out-Null
  }
}
```

**Bash trên Linux/macOS hoặc WSL**

```bash
(
  set -eu
  test_container=$(docker run --rm -d \
    -e POSTGRES_DB=blue_moon_test -e POSTGRES_USER=blue_moon_test \
    -e POSTGRES_PASSWORD=blue_moon_test -p 127.0.0.1::5432 postgres:18.6)
  trap 'docker stop "$test_container" >/dev/null' EXIT

  test_binding=$(docker port "$test_container" 5432/tcp)
  export TEST_DATABASE_URL="postgresql://blue_moon_test:blue_moon_test@${test_binding}/blue_moon_test"
  for attempt in {1..30}; do
    if docker exec "$test_container" pg_isready -q -h 127.0.0.1 -U blue_moon_test -d blue_moon_test; then
      break
    fi
    sleep 1
  done
  docker exec "$test_container" pg_isready -h 127.0.0.1 -U blue_moon_test -d blue_moon_test
  npm run test:db:init
  npm test
)
```

Các ca API gửi request HTTP đến Express trên cổng loopback tự chọn. Các nhóm phiên, tra cứu tài khoản, gán/chuyển chủ, hóa đơn và quyền thanh toán/phản ánh dùng fixture riêng. Ca DB 04 chạy SQL trực tiếp với PostgreSQL và rollback dữ liệu kiểm thử. Nếu chạy các lệnh npm riêng với PostgreSQL thử đã có, đặt `TEST_DATABASE_URL` trong cùng terminal. `DATABASE_URL` dùng cho Prisma generate và backend. `TEST_DATABASE_URL` phải trỏ tới database PostgreSQL local tên `blue_moon_test` hoặc `blue_moon_test_*`. Chỉ chạy `test:db:init` khi database còn trống. `npm test` có thể chạy lại trên database thử đã khởi tạo. Để chạy riêng BE17, dùng `node --test test/accounts.test.mjs`. Để chạy riêng DB 04, dùng `node --test test/db-04.test.mjs`.

Để kiểm tra riêng [quyền gửi xe sau chuyển chủ và kỳ vé tháng](docs/verification.md#hồi-quy-gửi-xe), chạy `node --test test/parking.test.mjs test/transfer-access.test.mjs` khi `TEST_DATABASE_URL` đã trỏ đến DB thử được khởi tạo. Kết nối Prisma dùng UTC. Nếu DB cũ từng dùng phiên khác UTC, xem [cách đối soát mốc vé](docs/database.md#gửi-xe) trước khi triển khai.

[Backend CI](../.github/workflows/ci.yml) kiểm tra install, generate, typecheck, hồi quy trên PostgreSQL mới và Docker build trên Ubuntu. Job Windows chạy install, generate và typecheck với cùng phiên bản Node.js. Để chạy hồi quy trên máy Windows, dùng khối PowerShell ở trên với Docker Desktop.

## Nơi tìm mã

| Đường dẫn | Nội dung |
| --- | --- |
| [`src/`](src/) | Routes, controllers, services và repositories của Express |
| [`prisma/schema.prisma`](prisma/schema.prisma) | Prisma schema |
| [`database/`](database/) | SQL, migration, seed và Docker Compose cho PostgreSQL local |
| [`contracts/openapi.yaml`](contracts/openapi.yaml) | Đường dẫn, request và response của API |
| [`docs/`](docs/README.md) | Kiến trúc backend, hướng dẫn tích hợp API, database và các ca kiểm tra |
