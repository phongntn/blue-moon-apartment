# Blue Moon — PostgreSQL local

Môi trường phát triển cho đăng nhập, quản lý tài khoản chủ nhà, căn hộ, chuyển chủ và cư trú. Compose sử dụng bản schema từ ERD ở `../blue_moon_postgresql.sql`.

## Khởi động bằng Compose

Từ thư mục `database/local-db`, khi Docker đang chạy:

```bash
docker compose up -d --wait
docker compose exec db psql -U blue_moon -d blue_moon
```

Lần đầu trên volume trống, PostgreSQL chạy baseline → migration 002–015 theo thứ tự → `seed.sql`. Các lần khởi động sau dùng lại schema và dữ liệu trong volume. `docker compose down` giữ volume. PostgreSQL nghe trên `127.0.0.1:55432`. Nếu cổng đã được dùng, sao chép `.env.example` thành `.env` và sửa `BLUE_MOON_DB_PORT`.

Migration `014_parking_monthly_fee.sql` khai báo loại phí `PARKING_MONTHLY`. Migration 015 đồng bộ sức chứa và tọa độ với sơ đồ FE-Admin. B1 và B2 có 78 ô mỗi hầm, B3 có 75 ô. Ô dư được đánh dấu ngừng sử dụng và giữ liên kết với các lượt gửi cũ.

Nếu volume đã từng dùng bản hầm thử nghiệm, đối chiếu loại phí `PARKING_MONTHLY` và cột `parking_space.retired_at` riêng. Khi chưa có loại phí, áp `014_parking_monthly_fee.sql`. Khi chưa có bố trí 78/78/75, áp `015_sync_car_basement_layout.sql`. Ví dụ PowerShell dưới đây áp migration 015 từ thư mục hiện tại.

```powershell
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Get-Content -Raw -Encoding utf8 ./migrations/015_sync_car_basement_layout.sql |
    docker compose exec -T db psql -U blue_moon -d blue_moon -v ON_ERROR_STOP=1
```

Thêm `--profile app` trước `up` để chạy cả backend trong Docker, thêm `--profile simulator` để chạy Simulator dùng chung với backend và database trong project `blue-moon-data-sim`. API mặc định nghe trên `127.0.0.1:3000` và kết nối PostgreSQL qua địa chỉ `db:5432` trong mạng Compose. Có thể đổi cổng API trên máy bằng `BLUE_MOON_API_PORT` trong `.env`.

Xem [hướng dẫn demo LAN](../../README.md#demo-desktop-và-android-qua-lan) để chạy project Compose riêng với PostgreSQL nội bộ. Local, LAN và Simulator đều dùng cùng `seed.sql`, với căn ở tầng 6–25, thiết bị và cảnh báo cháy mô phỏng.

Chuỗi kết nối mặc định cho backend chạy trên cùng máy:

```dotenv
DATABASE_URL=postgresql://blue_moon:blue_moon_local@127.0.0.1:55432/blue_moon
```

Database Compose mặc định và schema đều có tên `blue_moon`. Dùng tên đầy đủ như `blue_moon.apartment` trong truy vấn SQL. `blue_moon_local` là mật khẩu kết nối PostgreSQL của môi trường local.

## Dữ liệu mẫu

| Username | Vai trò | Trạng thái | Căn ban đầu |
| --- | --- | --- | --- |
| `admin` | `ADMIN` | `ACTIVE` | Tài khoản ban quản lý |
| `hung` | `HOMEOWNER` | `ACTIVE` | A0601 |
| `lan` | `HOMEOWNER` | `ACTIVE` | A0602 |
| `locked` | `HOMEOWNER` | `LOCKED` | A0607 |
| `chunha004`–`chunha120` | `HOMEOWNER` | `ACTIVE` | Một căn mỗi tài khoản |
| `kythuat` | `TECHNICIAN` | `ACTIVE` | Tài khoản kỹ thuật viên |
| `baove` | `GUARD` | `ACTIVE` | Tài khoản bảo vệ |

Mật khẩu tài khoản app trong seed là `BlueMoonLocal!2026`. Có 360 căn (18 căn/tầng, tầng 6–25) và 120 tài khoản chủ nhà có họ tên đầy đủ. Mỗi chủ sở hữu một căn và có hồ sơ thường trú tại căn đó, tổng 120 căn đã bán và 240 căn chưa bán. A0603 chưa được gán chủ. A0601 có dữ liệu cư trú để thử chuyển chủ. Seed cũng tạo 6 thang máy dùng chung, 5 camera và 4 chuông báo cháy mỗi tầng, cộng 3 thiết bị chung và một sự kiện cháy mô phỏng.

Các ô đỗ ô tô do migration 015 tạo theo bản đồ. Seed tạo xe, lượt gửi đang mở và lượt chiếm ô tương ứng, chọn các ô chẵn. B1 có 39/78 ô có xe, B2 có 39/78, B3 có 37/75 (làm tròn xuống). Tổng cộng 115 xe mẫu `30A-200.01`–`30A-201.15` đang đỗ lúc khởi tạo, trong đó 77 xe có đăng ký và vé tháng hợp lệ của kỳ hiện tại, 38 xe dùng vé lượt. Database lưu biển dạng chuẩn hóa (ví dụ `30A20001`) để tra cứu qua API; hai ứng dụng hiển thị dấu gạch ngang và dấu chấm.

Sau khi vào `psql`, kiểm tra trạng thái ban đầu:

```sql
SELECT a.apartment_number, u.username AS homeowner
FROM blue_moon.apartment a
LEFT JOIN blue_moon.current_apartment_ownership o USING (apartment_id)
LEFT JOIN blue_moon.user_account u ON u.account_id = o.homeowner_account_id
ORDER BY a.apartment_number;
```

Kết quả có 360 dòng, trong đó A0601 có chủ `hung`, A0602 có chủ `lan`, A0603 có chủ `NULL`.

## Database local trống

Nếu dùng Windows, có thể dựng database local bằng Compose trong PowerShell theo phần đầu trang. Các khối lệnh Bash để chạy SQL trực tiếp và diễn tập nâng cấp bên dưới dùng được trong WSL với bộ công cụ dòng lệnh PostgreSQL.

Dùng PostgreSQL 18, một database trống riêng và tài khoản được quyền tạo schema, đối tượng và extension `btree_gist`. Chạy Bash từ `BE/database/local-db`, đặt `BLUE_MOON_EMPTY_URL` trỏ đến database đó rồi kiểm tra đích kết nối.

```bash
psql "${BLUE_MOON_EMPTY_URL:?}" -X -c '\conninfo'
```

```bash
(
  set -euo pipefail
  psql_target=(psql "${BLUE_MOON_EMPTY_URL:?}" -X -v ON_ERROR_STOP=1)
  "${psql_target[@]}" -f ../blue_moon_postgresql.sql
  for file in migrations/0{02..15}_*.sql; do
    "${psql_target[@]}" -f "$file"
  done
)
```

Nếu cần fixture, chạy seed một lần sau khi toàn bộ lệnh trên hoàn tất. Seed cần quyền tạo extension `pgcrypto`.

```bash
psql "${BLUE_MOON_EMPTY_URL:?}" -X -v ON_ERROR_STOP=1 -f seed.sql
```

## Nâng database cũ

### Sao lưu và phục hồi thử

Chuẩn bị database PostgreSQL 18 trống dành cho diễn tập. Đặt `BLUE_MOON_SOURCE_URL` cho nguồn sao lưu và `BLUE_MOON_UPGRADE_URL` cho bản sao thử. Với Compose local, URL từ host dùng cổng loopback của project chứa volume tương ứng. Kiểm tra đích của cả hai URL và tạm dừng backend cùng các tiến trình ghi trong thời gian lấy mốc đối chiếu và sao lưu. Các lệnh áp SQL bên dưới chạy trên bản sao thử riêng.

```bash
(
  set -euo pipefail
  psql "${BLUE_MOON_SOURCE_URL:?}" -X -c '\conninfo'
  psql "${BLUE_MOON_UPGRADE_URL:?}" -X -c '\conninfo'
  backup=$(mktemp "${TMPDIR:-/tmp}/blue-moon-before-upgrade.XXXXXX.dump")
  printf 'Backup %s\n' "$backup"
  pg_dump --dbname="$BLUE_MOON_SOURCE_URL" --format=custom --file="$backup"
  pg_restore --list "$backup" >/dev/null
  pg_restore --dbname="$BLUE_MOON_UPGRADE_URL" --exit-on-error --no-owner --no-privileges "$backup"
)
```

Ghi lại đường dẫn archive. Giữ backup ở nơi được phép lưu dữ liệu. Đối chiếu số bản ghi và các khóa, liên kết, mốc thời gian, tiền hóa đơn và phân bổ trên bản sao với dữ liệu nguồn tại mốc sao lưu.

### Xác định mốc schema đã áp

Đối chiếu lịch sử vận hành với schema thực tế. Xem schema của bản sao bằng `pg_dump --dbname="$BLUE_MOON_UPGRADE_URL" --schema-only --schema=blue_moon`. Bảng dưới chỉ các dấu mốc cần xem. So với SQL tương ứng để xác nhận toàn bộ migration khi có khác biệt hoặc thiếu lịch sử. Nếu thấy một migration áp dở hoặc có khoảng trống giữa các mốc, dừng và đối chiếu trước khi chọn mốc bắt đầu.

| Mốc | Đối tượng hoặc định nghĩa cần thấy |
| --- | --- |
| 001 (baseline) | Schema `blue_moon` và các bảng gốc như `apartment`, `user_account`, `payment` |
| 002 | `ownership_assignment.ex_ownership_apartment_period` và extension `btree_gist` |
| 003 | `user_account_username_normalized_check` và unique constraint `user_account_username_key` |
| 004 | `residency.ex_residency_resident_period` |
| 005 | Bảng `auth_session` và index `ix_auth_session_account_active` |
| 006 | `fee_rate_month_boundaries_check` và `ex_fee_rate_period` |
| 007 | Cột generated `invoice_item.line_amount` dùng `round(quantity * unit_price, 0)` |
| 008 | `payment.resolved_by_account_id`, FK và `payment_confirmation_evidence_check` |
| 009 | `service_request_closed_check`, `request_history_action_check`, `announcement_apartment`, `announcement_read` và các cột mới của `announcement` |
| 010 | Constraint trạng thái/loại thiết bị và trigger `facility_status_history_apply` |
| 011 | Các cột loại xe/phí lượt, `uq_registration_active_vehicle` và `uq_pass_registration_month` |
| 012 | Bảng `auth_session_used_refresh_token` lưu các hash refresh token đã đổi |
| 013 | Trigger `apartment_status_history_apply` và partial unique index `uq_alert_payment_due_invoice` |
| 014 | Loại phí `PARKING_MONTHLY` trong `blue_moon.fee_type` |
| 015 | Cột `parking_space.retired_at` và sức chứa B1/B2/B3 lần lượt là 78/78/75 |

### Áp các migration còn thiếu

Đặt `BLUE_MOON_LAST_MIGRATION` theo mốc liên tục đã xác minh (ví dụ `007`, hoặc `001` nếu mới có baseline). Giữ bản sao tách khỏi các tiến trình ghi trong suốt lượt nâng. Mỗi migration tự mở và đóng transaction. Khi một bước báo lỗi, `ON_ERROR_STOP` và Bash thoát tại bước đó. Các migration trước đó đã commit vẫn hiện diện.

```bash
(
  set -euo pipefail
  psql_target=(psql "${BLUE_MOON_UPGRADE_URL:?}" -X -v ON_ERROR_STOP=1)
  [[ "${BLUE_MOON_LAST_MIGRATION:?}" =~ ^(00[1-9]|01[0-5])$ ]]
  for file in migrations/0{02..15}_*.sql; do
    name=${file##*/}
    number=${name%%_*}
    (( 10#$number > 10#$BLUE_MOON_LAST_MIGRATION )) || continue
    if [[ "$number" == 008 ]]; then
      "${psql_target[@]}" -f preflight-008.sql
    fi
    "${psql_target[@]}" -f "$file"
  done
)
```

#### Điều kiện dừng trước 008

[Preflight 008](preflight-008.sql) chỉ đọc. Chạy riêng bằng `psql "${BLUE_MOON_UPGRADE_URL:?}" -X -v ON_ERROR_STOP=1 -f preflight-008.sql` trên bản sao đã qua 007. Kết quả liệt kê ID, phương thức, mốc ghi xác nhận và việc mã chứng từ có được điền hay chưa. Preflight trả mã lỗi nếu có bất kỳ giao dịch `SUCCEEDED` cũ nào. [Migration 008](migrations/008_payment_confirmation.sql) thêm cột người xác nhận và ràng buộc trong cùng bước, nên mọi giao dịch thành công có sẵn đều thiếu người xác nhận trong schema cũ, kể cả khi có mã chứng từ.

Giữ bản sao và archive ở bước dừng. Với từng giao dịch, đối chiếu số tiền, phương thức, mã chứng từ và bằng chứng xác định tài khoản đã xác nhận tại thời điểm đó. Khi bất kỳ giao dịch nào thiếu chứng từ hoặc chưa xác minh được người xác nhận, giữ mốc 007 và chuyển hồ sơ cho chủ dữ liệu xử lý. Khi đủ chứng cứ cho mọi dòng, đưa quy trình nâng riêng ra review trên bản sao. Trong một transaction, quy trình đó thêm cột/FK, điền thông tin đã đối chiếu, áp ràng buộc tương đương 008 và kiểm tra lại số dòng, ID, lịch sử, số tiền và phân bổ. Ghi bằng chứng và mốc tương đương `008` đã áp để tiếp tục từ `009`. Giữ SQL 008 đã phát hành cho các lượt dựng mới và các database đủ điều kiện áp nguyên bản.

#### Migration 012 và phiên đăng nhập

Mốc diễn tập F2 là `011`. Áp `012` của F3 trước khi khởi động bản backend này. Giữ backend cũ dừng trong lúc áp migration và cho đến lúc chạy backend mới để mọi lần refresh sau mốc chuyển đều ghi hash đã dùng. Migration sao chép hash liền trước mà mỗi phiên còn lưu. Các hash cũ hơn đã bị ghi đè trước mốc này không thể phục hồi.

#### Điều kiện dừng trước 013

Chạy truy vấn sau trên bản sao ở mốc `012` để tìm các hóa đơn có nhiều cảnh báo `PAYMENT_DUE`.

```sql
SELECT invoice_id, array_agg(alert_id ORDER BY alert_id) AS alert_ids
FROM blue_moon.alert
WHERE alert_type = 'PAYMENT_DUE'
GROUP BY invoice_id
HAVING count(*) > 1;
```

Nếu có kết quả, giữ bản sao ở mốc `012` để đối chiếu từng cảnh báo và các dòng `alert_recipient` liên quan. Chỉ tiếp tục sau khi chủ dữ liệu xác nhận cách xử lý trạng thái gửi và đã đọc của từng người nhận. Nếu áp `013` khi vẫn còn trùng, PostgreSQL rollback cả trigger và index trong migration này.

### Xác minh và khôi phục

- Đối chiếu tài khoản, các lần gán chủ, cư trú, hóa đơn, giao dịch và phân bổ đã có. Kiểm tra cột `line_amount` sau 007 làm tròn đến đồng và đối chiếu thay đổi tổng hóa đơn với phân bổ đã ghi nhận nếu có dòng lẻ.
- Xác nhận ràng buộc chứng từ (008), trạng thái đóng và dòng lịch sử phản ánh (009), trigger thiết bị (010), cùng ràng buộc xe, đăng ký đang hiệu lực và vé tháng (011).
- Xác nhận mỗi hash liền trước còn lưu ở mốc `011` có một dòng tương ứng trong bảng lịch sử của `012` ngay sau migration.
- Sau `013`, đối chiếu trạng thái căn hộ, lịch sử, cảnh báo và người nhận đã tồn tại. Trên database thử có seed, chạy [ca DB 04](../../test/db-04.sql) từ thư mục này bằng `psql "${BLUE_MOON_EMPTY_URL:?}" -X -v ON_ERROR_STOP=1 -f ../../test/db-04.sql` hoặc dùng `BLUE_MOON_UPGRADE_URL` cho bản sao thử. Ca kiểm tra cả hai loại đổi trạng thái, từ chối trạng thái cũ sai và cảnh báo trùng, rồi rollback dữ liệu kiểm thử. `npm test` cũng chạy ca này.
- Nếu cần fixture riêng cho thử nghiệm sau migration cuối, chạy `psql "${BLUE_MOON_UPGRADE_URL:?}" -X -v ON_ERROR_STOP=1 -f seed.sql` một lần. Khởi động backend với URL của bản sao, gọi `GET /health` và thử đọc dữ liệu có sẵn. Sau 005, access token phát hành trước khi có claim `sid` cần được thay bằng phiên đăng nhập mới.
- Khi migration thất bại, giữ backup và bản sao dừng để đối chiếu dữ liệu với thông báo PostgreSQL. Nếu cần quay về mốc sao lưu, phục hồi archive sang một database trống khác bằng `pg_restore --exit-on-error --no-owner --no-privileges` và kiểm tra lại dữ liệu trước khi trỏ backend vào đó.
