# Blue Moon — PostgreSQL local

Môi trường phát triển cho đăng nhập, quản lý tài khoản chủ nhà, căn hộ, chuyển chủ và cư trú. Compose sử dụng bản schema từ ERD ở `../blue_moon_postgresql.sql`.

## Khởi động

Từ thư mục `database/local-db`, khi Docker đang chạy:

```bash
docker compose up -d --wait
docker compose exec db psql -U blue_moon -d blue_moon
```

Lần đầu trên volume trống, PostgreSQL chạy schema gốc → migration 002 → migration 003 → migration 004 → migration 005 → migration 006 → migration 007 → migration 008 → migration 009 → migration 010 → migration 011 → `seed.sql`. Các lần khởi động sau dùng lại volume. PostgreSQL nghe trên `127.0.0.1:55432`. Nếu cổng đã được dùng, sao chép `.env.example` thành `.env` và sửa `BLUE_MOON_DB_PORT`.

Thêm `--profile app` trước `up` để chạy cả backend trong Docker. API mặc định nghe trên `127.0.0.1:3000` và kết nối PostgreSQL qua địa chỉ `db:5432` trong mạng Compose. Có thể đổi cổng API trên máy bằng `BLUE_MOON_API_PORT` trong `.env`.

Chuỗi kết nối mặc định cho backend chạy trên cùng máy:

```dotenv
DATABASE_URL=postgresql://blue_moon:blue_moon_local@127.0.0.1:55432/blue_moon
```

Tên database và schema đều là `blue_moon`. Dùng tên đầy đủ như `blue_moon.apartment` trong truy vấn SQL. Nếu sau này ORM yêu cầu cấu hình schema, đặt thành `blue_moon`. `blue_moon_local` là mật khẩu kết nối PostgreSQL của môi trường local.

## Dữ liệu mẫu

| Username | Vai trò | Trạng thái | Căn ban đầu |
| --- | --- | --- | --- |
| `admin` | `ADMIN` | `ACTIVE` | Tài khoản ban quản lý |
| `hung` | `HOMEOWNER` | `ACTIVE` | A101, A102 |
| `lan` | `HOMEOWNER` | `ACTIVE` | Chưa có căn |
| `locked` | `HOMEOWNER` | `LOCKED` | Chưa có căn |

Mật khẩu tài khoản app trong seed là `BlueMoonLocal!2026`. A103 chưa được gán chủ. A101 có một bản ghi cư trú để kiểm tra rằng chuyển chủ giữ nguyên người đang ở. Seed chạy lại sẽ điền dữ liệu mẫu còn thiếu và giữ lịch sử gán chủ đã phát sinh.

Sau khi vào `psql`, kiểm tra trạng thái ban đầu:

```sql
SELECT a.apartment_number, u.username AS homeowner
FROM blue_moon.apartment a
LEFT JOIN blue_moon.current_apartment_ownership o USING (apartment_id)
LEFT JOIN blue_moon.user_account u ON u.account_id = o.homeowner_account_id
ORDER BY a.apartment_number;
```

Kết quả gồm A101 và A102 có chủ `hung`, A103 có chủ `NULL`.

## Quy tắc trong database

Migration 002 cấm hai khoảng gán chủ của cùng một căn giao nhau, kể cả các lần gán đã kết thúc. Khoảng hiệu lực có dạng `[effective_from, effective_until)`, nên lần gán cũ có thể kết thúc đúng mốc lần gán mới bắt đầu. Backend sau này vẫn cần kiểm tra quyền Admin, trạng thái và vai trò tài khoản nhận, phát hiện yêu cầu dựa trên lần gán cũ và thực hiện thao tác chuyển chủ trong một transaction.

Migration 004 cấm các khoảng cư trú của cùng một người chồng nhau theo `[move_in_date, move_out_date)`. Hai lần cư trú được phép có ngày ra cũ trùng ngày vào mới. Ràng buộc dùng `btree_gist`, đã được cài bởi migration 002.

Nếu đã có sẵn PostgreSQL 18, cậu có thể áp cùng bộ SQL vào một **database local trống dành riêng cho Blue Moon** bằng lệnh sau từ thư mục này. Thay `DATABASE_URL` bằng chuỗi kết nối của database đó.

```bash
psql "$DATABASE_URL" -X -v ON_ERROR_STOP=1 \
  -f ../blue_moon_postgresql.sql \
  -f migrations/002_ownership_no_overlap.sql \
  -f migrations/003_normalize_usernames.sql \
  -f migrations/004_residency_no_overlap.sql \
  -f seed.sql
```

Dừng Compose và giữ dữ liệu bằng `docker compose down`. Muốn thử lại ca dữ liệu gốc thì dùng một database/volume local trống. Init script của Compose chạy khi volume trống, và seed chạy lại sẽ giữ các lần chuyển chủ đã có.

## Áp migration 004 cho volume đang dùng

Nếu volume đã có baseline và migration 002–003, chạy từ `BE/database/local-db` và dùng đúng tên project Compose của volume đó. Sao lưu database trước khi áp SQL.

```bash
docker compose up -d --wait db
be08_backup="$HOME/blue-moon-before-004-$(date +%Y%m%d-%H%M%S).dump"
docker compose exec -T db pg_dump -U blue_moon -d blue_moon -Fc > "$be08_backup"
```

Kiểm tra `pg_dump` thành công và giữ file sao lưu. Chạy câu lệnh dưới để xem ràng buộc 004 đã có trên đúng database chưa.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -c \
  "SELECT conname FROM pg_constraint WHERE conrelid = 'blue_moon.residency'::regclass AND conname = 'ex_residency_resident_period';"
```

Nếu kết quả là `0 rows`, áp migration một lần rồi gọi lại câu kiểm tra. Giữ volume hiện tại trong suốt quá trình.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 \
  < migrations/004_residency_no_overlap.sql
```

Nếu dữ liệu lịch sử đã có khoảng chồng nhau, PostgreSQL báo lỗi và hoàn tác migration. Giữ file sao lưu, đối chiếu các bản ghi và sửa mốc theo dữ liệu nghiệp vụ rồi chạy lại. Sau khi ràng buộc xuất hiện, khởi động lại backend với `docker compose --profile app up --build -d --wait`.

## Áp migration 005 cho volume đang dùng

Nếu volume đã có migration 004, sao lưu như mục trên rồi kiểm tra bảng phiên đã có chưa.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -c   "SELECT to_regclass('blue_moon.auth_session');"
```

Nếu kết quả rỗng, áp migration một lần rồi khởi động lại backend. Sau khi nâng cấp, mọi access token cũ không có claim `sid` sẽ bị từ chối, nên người dùng cần đăng nhập lại.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1   < migrations/005_auth_session.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 006 và biểu phí mẫu cho volume đang dùng

Nếu volume đã có migration 005, sao lưu rồi kiểm tra ràng buộc đơn giá đã có chưa.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -c \
  "SELECT conname FROM pg_constraint WHERE conname = 'ex_fee_rate_period';"
```

Nếu kết quả là `0 rows`, áp migration rồi chạy lại seed để thêm loại phí điện, nước và đơn giá mẫu. Seed bỏ qua dữ liệu đã có. Migration thất bại nếu bảng `fee_rate` đã có mốc không phải ngày 1 hoặc các khoảng chồng nhau.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 \
  < migrations/006_fee_rate_periods.sql
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 < seed.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 007 cho volume đang dùng

Migration 007 cần PostgreSQL 17 trở lên và đổi cách làm tròn thành tiền của các dòng hóa đơn đã có. Sau khi sao lưu, áp migration rồi chạy lại seed để thêm phí quản lý mẫu.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 \
  < migrations/007_invoice_whole_vnd.sql
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 < seed.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 008 cho volume đang dùng

Sau khi sao lưu, áp migration rồi khởi động lại backend. Migration thất bại nếu đã có giao dịch `SUCCEEDED` thiếu `provider_reference`.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 \
  < migrations/008_payment_confirmation.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 009 cho volume đang dùng

Migration thất bại nếu có phản ánh đã đóng mà thiếu `closed_at`, hoặc dòng lịch sử có `action_type` khác `SUBMITTED`, `STATUS_CHANGED`, `REPLIED`. Danh mục phản ánh nằm trong `seed.sql`; với volume cũ, chạy riêng câu `INSERT INTO request_category` trong file đó.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1   < migrations/009_feedback_announcements.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 010 cho volume đang dùng

Migration thất bại nếu đã có thiết bị mang trạng thái hoặc loại ngoài danh sách. Vai trò `TECHNICIAN`, tài khoản `kythuat` và thiết bị mẫu nằm trong `seed.sql`; chạy lại seed sau migration để thêm chúng.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 \
  < migrations/010_facility_status.sql
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 < seed.sql
docker compose --profile app up --build -d --wait
```

## Áp migration 011 cho volume đang dùng

Migration thất bại nếu đã có xe khác loại `CAR`, `MOTORBIKE`, hoặc một xe có nhiều đăng ký đang chờ hay đã duyệt. Vai trò `GUARD`, tài khoản `baove`, loại vé, khu và ô đỗ mẫu nằm trong `seed.sql`.

```bash
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1   < migrations/011_parking.sql
docker compose exec -T db psql -U blue_moon -d blue_moon -X -v ON_ERROR_STOP=1 < seed.sql
docker compose --profile app up --build -d --wait
```
