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
| [Seed](../database/local-db/seed.sql) | Tạo tài khoản, căn hộ, gán chủ và cư trú mẫu để kiểm tra. |
| [Prisma schema](../prisma/schema.prisma) | Ánh xạ các bảng để code TypeScript truy vấn qua Prisma Client. |

Khi tạo một volume trống, Docker Compose chạy baseline → migration 002 → migration 003 → migration 004 → migration 005 → seed. Khi khởi động lại volume đã có dữ liệu, PostgreSQL dùng schema hiện có và bỏ qua các script khởi tạo. `npx prisma generate` tạo client TypeScript từ `prisma/schema.prisma`. Thay đổi cấu trúc PostgreSQL được áp bằng SQL. [Cấu hình Compose](../database/local-db/compose.yaml) · [Cấu hình Prisma](../prisma.config.ts)

Khi thêm một migration, cập nhật thứ tự khởi tạo trong Compose cho môi trường mới. Với volume đang dùng, sao lưu, xác nhận migration nào đã áp và chạy riêng migration còn thiếu trên từng môi trường. Kiểm tra cả trường hợp dựng mới và nâng schema từ dữ liệu đã có.

## Tài khoản, căn hộ và lịch sử

| Bảng | Ý nghĩa |
| --- | --- |
| `user_account`, `role` | Tài khoản đăng nhập và role được gán. |
| `apartment` | Thông tin căn hộ, gồm mã căn, diện tích, tầng và trạng thái. |
| `ownership_assignment` | Lịch sử tài khoản chủ nhà theo căn hộ, kèm mốc hiệu lực, lý do và tài khoản thao tác. |
| `resident`, `residency` | Hồ sơ cư dân và các lần cư trú tại căn hộ. |
| `auth_session` | Mỗi lần đăng nhập là một phiên. Chỉ lưu SHA-256 của refresh token hiện tại và token liền trước, kèm mốc hết hạn và thu hồi. |

Một tài khoản chủ nhà có thể quản lý nhiều căn. Tại một thời điểm, mỗi căn có tối đa một lần gán chủ hiệu lực. Mỗi khoảng dùng quy ước `[effective_from, effective_until)`, nghĩa là có hiệu lực từ mốc bắt đầu cho tới trước mốc kết thúc. `effective_until = NULL` là khoảng chưa có ngày kết thúc. Database cho phép hai lần gán liền kề dùng cùng một mốc chuyển giao.

Khi gán hoặc chuyển chủ, backend khóa hàng `apartment` tương ứng trong transaction. Chuyển chủ so sánh `expectedAssignmentId` với lần gán hiện tại, rồi dùng cùng một thời điểm để đóng lần gán cũ và tạo lần gán mới. Cư dân và lịch sử cư trú giữ nguyên. API căn hộ tính quyền từ lần gán hiệu lực của tài khoản hiện tại. [Transaction gán và chuyển chủ](../src/repositories/ownership.repository.ts)

`resident` là hồ sơ của một người. `residency` giữ từng khoảng `[move_in_date, move_out_date)`. Ngày ra là ngày đầu tiên người đó không còn ở căn, và `NULL` biểu thị chưa ghi nhận ngày ra. Một người có thể ra khỏi căn cũ và vào căn mới cùng ngày. `uq_residency_open` giới hạn một khoảng chưa kết thúc còn migration 004 dùng `EXCLUDE USING gist` để kiểm tra mọi cặp khoảng cho cùng `resident_id`. Khi chủ nhà đọc lịch sử, API chỉ hiện hồ sơ cư dân trên những dòng cư trú đang hiệu lực. [Transaction cư trú](../src/repositories/residency.repository.ts)

Mỗi lần refresh thay `refresh_token_hash` bằng hash mới và chuyển hash cũ sang `previous_token_hash` trong cùng một transaction. Nếu ai đó gửi lại token khớp `previous_token_hash`, phiên bị thu hồi. Access token mang claim `sid`, và mỗi request kiểm tra phiên đó chưa bị thu hồi, chưa hết hạn và tài khoản còn `ACTIVE`. Khóa tài khoản sẽ thu hồi mọi phiên trong cùng transaction. [Truy vấn phiên](../src/repositories/session.repository.ts)

## Sử dụng volume local

- `docker compose down` giữ volume. Lần sau `up` tiếp tục dùng dữ liệu đó.
- Volume đã có dữ liệu cần áp riêng migration 004 sau khi sao lưu và kiểm tra schema. Nếu lịch sử đã có khoảng chồng nhau, migration thất bại và transaction hoàn tác. Đối chiếu các mốc xung đột trước khi chạy lại. [Cách nâng volume hiện có lên BE-08](../database/local-db/README.md#áp-migration-004-cho-volume-đang-dùng)
- Đổi `BLUE_MOON_DB_PASSWORD` trong file `.env` của Compose chỉ đổi cấu hình khởi tạo và thông tin backend dùng để kết nối. Với volume đã tạo, cần giữ mật khẩu hiện tại đồng bộ hoặc chủ động đổi mật khẩu của role PostgreSQL.
- Khi cần quay về dữ liệu seed gốc, tạo project Compose và volume riêng để thử. [Cách tạo môi trường kiểm tra](verification.md)
