# Database và vòng đời dữ liệu

Blue Moon dùng PostgreSQL 18. Tên database local và schema ứng dụng đều là `blue_moon`. Backend trong Docker truy cập `db:5432`; khi backend hoặc công cụ SQL chạy trên máy host, cổng mặc định là `127.0.0.1:55432`. [Cấu hình local và tài khoản mẫu](../database/local-db/README.md)

## Nguồn cấu trúc dữ liệu

| Tệp | Vai trò |
| --- | --- |
| [Schema SQL](../database/blue_moon_postgresql.sql) | Tạo schema, bảng, khóa, index và view ban đầu. |
| [Migration 002](../database/local-db/migrations/002_ownership_no_overlap.sql) | Cấm các khoảng gán chủ chồng nhau trên cùng căn, kể cả các khoảng đã kết thúc. |
| [Migration 003](../database/local-db/migrations/003_normalize_usernames.sql) | Chuẩn hóa username đã lưu và thêm ràng buộc `UNIQUE` cùng `CHECK`. |
| [Migration 004](../database/local-db/migrations/004_residency_no_overlap.sql) | Cấm các khoảng cư trú của cùng một người chồng nhau, kể cả ở các căn khác nhau và các khoảng đã kết thúc. |
| [Migration 005](../database/local-db/migrations/005_auth_session.sql) | Thêm bảng `auth_session` lưu phiên đăng nhập và hash refresh token. |
| [Migration 006](../database/local-db/migrations/006_fee_rate_periods.sql) | Buộc đơn giá bắt đầu và kết thúc vào ngày 1, cấm các khoảng đơn giá của cùng loại phí chồng nhau. |
| [Migration 007](../database/local-db/migrations/007_invoice_whole_vnd.sql) | Làm tròn `invoice_item.line_amount` đến đồng thay vì hai chữ số thập phân. |
| [Migration 008](../database/local-db/migrations/008_payment_confirmation.sql) | Thêm người xác nhận hoặc từ chối giao dịch; giao dịch `SUCCEEDED` phải có mã chứng từ và người xác nhận. |
| [Migration 009](../database/local-db/migrations/009_feedback_announcements.sql) | Ràng buộc trạng thái đóng của phản ánh và loại dòng lịch sử; thêm phạm vi nhận thông báo, bảng `announcement_apartment` và `announcement_read`. |
| [Migration 010](../database/local-db/migrations/010_facility_status.sql) | Giới hạn trạng thái và loại thiết bị; trigger ghi trạng thái hiện tại theo dòng lịch sử mới. |
| [Migration 011](../database/local-db/migrations/011_parking.sql) | Loại xe cho xe và khu đỗ; phí lượt ở loại vé; một đăng ký đang hiệu lực mỗi xe; một vé tháng mỗi tháng. |
| [Migration 012](../database/local-db/migrations/012_auth_session_used_refresh_token.sql) | Lưu mọi hash refresh token đã đổi từ lúc nâng cấp và chép hash liền trước còn lưu của phiên cũ. |
| [Migration 013](../database/local-db/migrations/013_apartment_status_alerts.sql) | Đồng bộ trạng thái căn hộ khi ghi lịch sử và giới hạn mỗi hóa đơn có tối đa một cảnh báo `PAYMENT_DUE`. |
| [Migration 014](../database/local-db/migrations/014_parking_monthly_fee.sql) | Khai báo loại phí `PARKING_MONTHLY`. |
| [Migration 015](../database/local-db/migrations/015_sync_car_basement_layout.sql) | Đồng bộ sức chứa và tọa độ với FE-Admin. B1/B2/B3 có 78/78/75 ô. Ô ngoài sơ đồ mang `retired_at` để giữ lịch sử và ngăn gán ô mới. |
| [Seed](../database/local-db/seed.sql) | Tạo 360 căn, 120 chủ nhà, cư trú, thiết bị bản đồ và 115 xe đang đỗ để kiểm tra. |
| [Prisma schema](../prisma/schema.prisma) | Ánh xạ các bảng để code TypeScript truy vấn qua Prisma Client. |

Khi tạo một volume trống, Docker Compose chạy baseline → migration 002–015 theo thứ tự → seed. Khi khởi động lại volume đã có dữ liệu, PostgreSQL dùng schema hiện có. `npm run prisma:generate` tạo client TypeScript từ `prisma/schema.prisma`. Thay đổi cấu trúc PostgreSQL được áp bằng SQL. [Cấu hình Compose](../database/local-db/compose.yaml) · [Cấu hình Prisma](../prisma.config.ts)

Khi thêm một migration, cập nhật thứ tự khởi tạo trong Compose cho môi trường mới. Với volume đang dùng, sao lưu, xác nhận migration nào đã áp và chạy riêng migration còn thiếu trên từng môi trường. Kiểm tra cả trường hợp dựng mới và nâng schema từ dữ liệu đã có.

## Tài khoản, căn hộ và lịch sử

| Bảng | Ý nghĩa |
| --- | --- |
| `user_account`, `role` | Tài khoản đăng nhập và role được gán. |
| `apartment` | Thông tin căn hộ, gồm mã căn, diện tích, tầng và trạng thái. |
| `apartment_status_history` | Các lần đổi trạng thái mua bán hoặc bàn giao, kèm trạng thái cũ, trạng thái mới và tài khoản thao tác. |
| `ownership_assignment` | Lịch sử tài khoản chủ nhà theo căn hộ, kèm mốc hiệu lực, lý do và tài khoản thao tác. |
| `resident`, `residency` | Hồ sơ cư dân và các lần cư trú tại căn hộ. |
| `fee_type`, `fee_rate` | Loại phí và lịch sử đơn giá theo khoảng `[effective_from, effective_until)`. |
| `utility_reading` | Chỉ số điện nước theo căn, loại và kỳ, kèm người ghi. `consumption` do PostgreSQL tính. |
| `auth_session` | Mỗi lần đăng nhập là một phiên. Lưu hash SHA-256 của refresh token hiện tại và token liền trước, kèm mốc hết hạn và thu hồi. |
| `auth_session_used_refresh_token` | Lưu hash đã đổi và phiên đã cấp token để nhận diện việc dùng lại. Xóa phiên sẽ xóa lịch sử hash của phiên đó. |

Một tài khoản chủ nhà có thể quản lý nhiều căn. Tại một thời điểm, mỗi căn có tối đa một lần gán chủ hiệu lực. Mỗi khoảng dùng quy ước `[effective_from, effective_until)`, nghĩa là có hiệu lực từ mốc bắt đầu cho tới trước mốc kết thúc. `effective_until = NULL` là khoảng chưa có ngày kết thúc. Database cho phép hai lần gán liền kề dùng cùng một mốc chuyển giao.

Khi gán hoặc chuyển chủ, backend khóa hàng `apartment` tương ứng trong transaction. Chuyển chủ so sánh `expectedAssignmentId` với lần gán hiện tại, rồi dùng cùng một thời điểm để đóng lần gán cũ và tạo lần gán mới. Cư dân và lịch sử cư trú giữ nguyên. API căn hộ tính quyền từ lần gán hiệu lực của tài khoản hiện tại. [Transaction gán và chuyển chủ](../src/repositories/ownership.repository.ts)

Khi chèn một dòng `apartment_status_history`, trigger khóa căn hộ, kiểm tra `previous_status` và cập nhật đúng cột `sale_status` hoặc `handover_status` trong cùng transaction. Trạng thái cũ sai khiến PostgreSQL từ chối dòng lịch sử với SQLSTATE `23514`. [Migration 013](../database/local-db/migrations/013_apartment_status_alerts.sql)

`resident` là hồ sơ của một người. `residency` giữ từng khoảng `[move_in_date, move_out_date)`. Ngày ra là ngày đầu tiên người đó không còn ở căn, và `NULL` biểu thị chưa ghi nhận ngày ra. Một người có thể ra khỏi căn cũ và vào căn mới cùng ngày. `uq_residency_open` giới hạn một khoảng chưa kết thúc còn migration 004 dùng `EXCLUDE USING gist` để kiểm tra mọi cặp khoảng cho cùng `resident_id`. Khi chủ nhà đọc lịch sử, API chỉ hiện hồ sơ cư dân trên những dòng cư trú đang hiệu lực. [Transaction cư trú](../src/repositories/residency.repository.ts)

Mỗi lần refresh thay `refresh_token_hash` và ghi hash cũ vào lịch sử trong cùng một transaction. Dùng lại token khớp lịch sử hoặc gửi hai yêu cầu đồng thời với cùng token đều thu hồi đúng phiên đã cấp token. Access token mang claim `sid`, và mỗi request kiểm tra phiên đó chưa bị thu hồi, chưa hết hạn và tài khoản còn `ACTIVE`. Khóa tài khoản sẽ thu hồi mọi phiên trong cùng transaction. [Truy vấn phiên](../src/repositories/session.repository.ts)

## Chỉ số và biểu phí

`utility_reading` giữ một dòng cho mỗi căn, loại dịch vụ và kỳ (`UNIQUE`). Kỳ là ngày 1 của tháng. PostgreSQL kiểm tra chỉ số mới không thấp hơn chỉ số cũ và tự tính `consumption`. Khi ghi hoặc sửa, backend khóa hàng `apartment` trong transaction để kiểm tra trùng, lấy chỉ số kỳ trước và cập nhật kỳ kế tiếp mà không bị request khác chen vào. Một chỉ số bị khóa sửa khi có `invoice_item` trỏ tới nó thuộc hóa đơn `ISSUED`. [Truy vấn chỉ số](../src/repositories/utility-reading.repository.ts)

Mỗi `fee_type` có nhiều `fee_rate`. `uq_fee_rate_open` giữ tối đa một đơn giá đang mở, còn migration 006 buộc mốc là ngày 1 và cấm hai khoảng chồng nhau, nên mỗi kỳ ứng với tối đa một đơn giá. Prisma schema bỏ ràng buộc `uq_fee_rate_open` để biểu diễn quan hệ một loại phí có nhiều đơn giá; PostgreSQL vẫn kiểm tra ràng buộc này. Chỉ số dùng `NUMERIC(18,3)`, đơn giá `NUMERIC(18,4)`, thành tiền làm tròn đến đồng. [Đổi đơn giá](../src/repositories/fee.repository.ts) · [Cách tính tiền](../src/services/fee.service.ts)

## Hóa đơn

Backend chỉ tạo hóa đơn ở trạng thái `ISSUED` và lưu số lượng, đơn vị, đơn giá vào `invoice_item`. `line_amount` do PostgreSQL tính và làm tròn đến đồng từ migration 007. `invoice_number` là `UNIQUE` và có dạng `HD-YYYYMM-<mã căn>`, nên mỗi căn và kỳ chỉ có một hóa đơn thường kỳ. Khi phát hành, backend khóa hàng `apartment`, đọc lại chỉ số và đơn giá trong cùng transaction rồi mới ghi. Dòng điện nước trỏ tới `utility_reading`, và chỉ số đó bị khóa sửa khi hóa đơn đã phát hành. [Transaction phát hành](../src/repositories/invoice.repository.ts) · [Cách tính các dòng](../src/services/invoice.service.ts)

Dòng phí vé tháng và khóa ngoại duy nhất `monthly_pass.invoice_item_id` được ghi trong cùng transaction phát hành. Cấp vé mới lấy khóa `FOR SHARE` trên căn để tuần tự với thao tác phát hành. Vé cấp sau hóa đơn giữ khóa ngoại rỗng để đối soát.

## Thanh toán

Mỗi `payment` có một hoặc nhiều `payment_allocation`, mỗi dòng trả một hóa đơn. `payment_reference` là mã client gửi để chống tạo trùng; `UNIQUE (payment_method, provider_reference)` chặn một mã chuyển khoản hoặc phiếu thu xác nhận hai giao dịch. Khi tạo giao dịch, backend khóa các hóa đơn theo thứ tự ID rồi kiểm tra số còn có thể trả, gồm cả khoản giữ của giao dịch `PENDING` chưa hết hạn. Khi xác nhận, backend khóa giao dịch, kiểm tra lại tổng đã thu không vượt tổng hóa đơn rồi chuyển `SUCCEEDED`. Giao dịch quá `expires_at` được ghi `EXPIRED` khi có thao tác chạm tới. [Transaction thanh toán](../src/repositories/payment.repository.ts)

## Phản ánh và thông báo

Phản ánh nằm ở `service_request`; mỗi thao tác thêm một dòng `request_history` với `action_type` là `SUBMITTED`, `STATUS_CHANGED` hoặc `REPLIED`. `current_status` luôn bằng `new_status` của dòng đổi trạng thái gần nhất vì cả hai được ghi trong cùng transaction sau khi khóa phản ánh. `closed_at` có giá trị đúng khi trạng thái là kết thúc. [Transaction phản ánh](../src/repositories/service-request.repository.ts)

Thông báo dùng `announcement` với `audience`. Khi `audience = 'APARTMENTS'`, các căn nhận nằm ở `announcement_apartment`. Quyền xem tính theo căn đang sở hữu tại lúc đọc. `announcement_read` giữ lần đọc đầu của từng tài khoản. [Truy vấn thông báo](../src/repositories/announcement.repository.ts)

Mỗi hóa đơn có tối đa một cảnh báo `PAYMENT_DUE` trong `alert`. Một cảnh báo có thể có nhiều người nhận, mỗi tài khoản có một dòng `alert_recipient` để ghi trạng thái gửi và mốc đọc riêng. [Migration 013](../database/local-db/migrations/013_apartment_status_alerts.sql)

## Thiết bị

`facility.current_status` chỉ đổi qua `facility_status_history`. Trigger `facility_status_history_apply` khóa thiết bị, kiểm tra `previous_status` bằng trạng thái hiện tại, rồi ghi `new_status` vào `facility`. Dòng đầu tiên có `previous_status` null và chỉ được có một. Vì vậy trạng thái hiện tại luôn bằng `new_status` của dòng lịch sử mới nhất. [Transaction cập nhật](../src/repositories/facility.repository.ts)

## Gửi xe

Với chủ nhà, BE lọc `parking_registration` và các `monthly_pass` đi kèm theo `submitted_by_account_id`. Tài khoản nộp gốc được giữ khi chuyển căn. Quyền tạo đơn dựa trên lần gán chủ còn hiệu lực của `apartment_id`. Khi tạo đơn, BE khóa căn bằng `FOR SHARE` rồi mới lấy giờ và kiểm tra lại chủ trong transaction `READ COMMITTED`. Nếu giao dịch chuyển chủ đã giữ khóa `FOR UPDATE`, yêu cầu tạo đơn phải đợi và đọc lại lần gán sau khi chuyển.

`uq_registration_active_vehicle` giữ tối đa một đơn `PENDING` hoặc `APPROVED` cho mỗi xe. Khi cấp vé, BE khóa đơn, kiểm tra trạng thái và so sánh kỳ với tháng của `requested_start_date` theo giờ Việt Nam. `uq_pass_registration_month` chặn trùng cặp đăng ký và `valid_from`. Cấp lại cùng kỳ nhận vé cũ, kể cả khi số vé trùng nhưng mốc giờ cũ bị lệch.

**Đối soát dữ liệu cũ.** [Kết nối Prisma](../src/db.ts) dùng UTC cho toàn bộ phiên để lưu đúng các mốc `timestamptz`. Ví dụ, đầu tháng 1 theo giờ Việt Nam là 17 giờ UTC ngày 31/12. Với vé cũ, check-in xét cả khoảng hiệu lực đã lưu và kỳ trong số vé chuẩn do API cấp. Vé đúng kỳ có thể tiếp tục dùng trong khoảng đã lưu kể từ đầu kỳ Việt Nam. Mốc đã lưu vẫn cần đối soát nếu từng dùng kết nối khác UTC. Truy vấn chỉ đọc sau liệt kê vé bắt đầu quá sớm hoặc lệch ranh giới tháng.

```sql
WITH periods AS (
    SELECT p.monthly_pass_id, p.pass_number, r.requested_start_date,
           p.valid_from AT TIME ZONE 'Asia/Ho_Chi_Minh' AS start_vn,
           p.valid_until AT TIME ZONE 'Asia/Ho_Chi_Minh' AS end_vn
    FROM blue_moon.monthly_pass p
    JOIN blue_moon.parking_registration r USING (registration_id)
)
SELECT * FROM periods
WHERE start_vn < date_trunc('month', requested_start_date::timestamp)
   OR start_vn <> date_trunc('month', start_vn)
   OR end_vn <> start_vn + interval '1 month';
```

`parking_session` là một lượt gửi; `exit_time` null nghĩa là xe còn trong bãi. `uq_vehicle_open_session` chặn một xe có hai lượt chưa ra. Khi xe vào, backend khóa dòng `parking_area` rồi đếm lượt chưa ra, nên các xe vào cùng khu xếp hàng và không vượt `capacity`. Ô đỗ ghi ở `parking_space_usage`; `uq_space_open_usage` chặn hai xe cùng một ô. Khi xe ra, backend khóa lượt gửi; lượt đã ra thì trả lại kết quả cũ. Phí lượt lấy từ `ticket_type.trip_fee`. [Transaction gửi xe](../src/repositories/parking.repository.ts)

## Sử dụng volume local

- `docker compose down` giữ volume. Lần sau `up` tiếp tục dùng dữ liệu đó.
- Với volume đã có dữ liệu, sao lưu, xác định mốc hiện tại và diễn tập các bước còn thiếu trên bản sao. Preflight 008 dừng khi có giao dịch `SUCCEEDED` từ trước migration để đối chiếu chứng từ và người xác nhận. [Runbook nâng database cũ](../database/local-db/README.md#nâng-database-cũ)
- Đổi `BLUE_MOON_DB_PASSWORD` trong file `.env` của Compose chỉ đổi cấu hình khởi tạo và thông tin backend dùng để kết nối. Với volume đã tạo, cần giữ mật khẩu hiện tại đồng bộ hoặc chủ động đổi mật khẩu của role PostgreSQL.
- Khi cần quay về dữ liệu seed gốc, tạo project Compose và volume riêng để thử. [Cách tạo môi trường kiểm tra](verification.md)
