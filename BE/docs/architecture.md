# Kiến trúc backend

Blue Moon chạy một ứng dụng Express trên Node.js. Express nhận HTTP, còn Prisma Client dùng adapter PostgreSQL để đọc và ghi vào schema `blue_moon`. [Điểm khởi động](../src/server.ts) · [Kết nối database](../src/db.ts)

```mermaid
flowchart LR
    Client[Frontend hoặc Postman] -->|HTTP| Routes[Express route và middleware]
    Routes --> Controller
    Controller --> Service
    Service --> Repository
    Repository -->|Prisma| PostgreSQL
```

| Tầng | Trách nhiệm trong repo |
| --- | --- |
| [Routes](../src/routes/) | Khai báo method và path, gắn middleware xác thực và đọc JSON. |
| [Controllers](../src/controllers/) | Lấy dữ liệu từ request, gọi service và ánh xạ kết quả sang HTTP status và JSON. |
| [Services](../src/services/) | Kiểm tra dữ liệu đầu vào và quyền nghiệp vụ, chuyển kết quả từ database sang dữ liệu API. |
| [Repositories](../src/repositories/) | Truy vấn Prisma và thực thi transaction khi ghi lịch sử gán chủ. |
| [Middleware](../src/middleware/) | Xác thực Bearer token, đặt `Cache-Control: no-store` cho API nghiệp vụ và chuẩn hóa lỗi HTTP. |

`app.ts` lắp các route nghiệp vụ dưới `/api/v1`. Health check ở `/health` gọi PostgreSQL trực tiếp qua Prisma để kiểm tra đọc được bảng tài khoản. [Cấu hình Express](../src/app.ts) · [Health controller](../src/controllers/health.controller.ts)

## Luồng đọc căn hộ

1. Middleware kiểm tra chữ ký và hạn của JWT. Backend tra lại tài khoản đang hoạt động và role hiện tại trong database.
2. Service chọn phạm vi đọc theo role. `ADMIN` thấy mọi căn. `HOMEOWNER` chỉ thấy căn có lần gán hiệu lực cho tài khoản đó tại thời điểm gọi.
3. Repository lọc dữ liệu theo phạm vi này. Service chuyển ID PostgreSQL sang chuỗi và định dạng `area` thành chuỗi thập phân hai chữ số trước khi controller trả response.

Do quyền căn hộ được xác định ở mỗi request, cùng một token còn hạn có thể xem được căn trước khi chuyển chủ và mất quyền với căn đó sau khi chuyển. [Xác thực](../src/services/auth.service.ts) · [Service căn hộ](../src/services/apartment.services.ts) · [Truy vấn căn hộ](../src/repositories/apartment.repository.ts)

## Khi thay đổi backend

1. Xác định actor, quyền dữ liệu và các nhánh lỗi trong story. Nếu thay đổi nội dung client gửi hoặc nhận, cập nhật [OpenAPI](../contracts/openapi.yaml) cùng với code.
2. Đặt quyết định nghiệp vụ trong service. Với thao tác cập nhật nhiều bản ghi như chuyển chủ, gom các bước đọc kiểm tra và ghi vào cùng một transaction theo mẫu [ownership repository](../src/repositories/ownership.repository.ts).
3. Nếu thay đổi cấu trúc dữ liệu, thêm SQL cho cả môi trường mới và môi trường đã có dữ liệu. Đồng bộ [Prisma schema](../prisma/schema.prisma) khi phần backend truy cập thay đổi và chạy lại `npx prisma generate`.
4. Chạy [các ca kiểm tra liên quan](verification.md) trên dữ liệu thử và kiểm tra contract trước khi bàn giao frontend.
