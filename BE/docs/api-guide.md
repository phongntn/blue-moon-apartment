# Hướng dẫn tích hợp API

Base URL mặc định là `http://127.0.0.1:3000/api/v1` khi gọi từ cùng máy chạy backend. Health check dùng `http://127.0.0.1:3000/health`. [Hướng dẫn bật backend](../README.md) · [Đặc tả OpenAPI](../contracts/openapi.yaml)

## Endpoint hiện có

Các path trong bảng tính từ `/api/v1`.

| Method và path | Quyền | Kết quả chính |
| --- | --- | --- |
| `POST /auth/login` | Công khai | `200`, trả `accessToken`, `expiresIn` và `user` trong `data`. |
| `GET /me` | Tài khoản có Bearer token hợp lệ | `200`, trả hồ sơ hiện tại trong `data`. |
| `GET /apartments` | `ADMIN`, `HOMEOWNER` | `200`, trả danh sách theo phạm vi quyền hiện tại. Chủ nhà chưa có căn nhận `data: []`. |
| `GET /apartments/{id}` | `ADMIN`, `HOMEOWNER` trong phạm vi căn được xem | `200`, trả chi tiết căn. |
| `POST /apartments/{id}/ownership-assignments` | `ADMIN` | `201`, tạo lần gán chủ đầu tiên. |
| `POST /apartments/{id}/ownership-transfers` | `ADMIN` | `201`, kết thúc lần gán đang hiệu lực và tạo lần gán mới. |

## Đăng nhập và đọc dữ liệu

- Gửi `username` và `password` dưới dạng JSON khi đăng nhập. Backend bỏ khoảng trắng ở hai đầu và chuyển username thành chữ thường. Dùng `data.accessToken` cho header `Authorization: Bearer <accessToken>` trên các request được bảo vệ.
- Access token có hạn `900` giây. Khi API trả `401 UNAUTHORIZED`, ứng dụng cần bỏ token cũ và đưa người dùng về đăng nhập. Bản hiện tại yêu cầu đăng nhập lại để lấy token mới.
- Các API nghiệp vụ trả dữ liệu thành công trong `data` và trả lỗi trong `error`. ID như `id`, `homeownerAccountId` và `assignmentId` là chuỗi số nguyên dương. `area` là chuỗi thập phân hai chữ số, ví dụ `"72.00"`. Thời điểm trả dạng ISO 8601 UTC.
- Danh sách căn hộ hiện trả toàn bộ các căn người dùng được phép xem. Chi tiết căn cho `ADMIN` có `currentOwnership`, với giá trị `null` nếu chưa có lần gán hiệu lực. Trường này được bỏ khỏi response của `HOMEOWNER`.

## Gán và chuyển chủ từ desktop

Lấy `id` của căn từ API danh sách. `homeownerAccountId` là ID của tài khoản `HOMEOWNER` đang hoạt động. Khi kiểm thử bằng seed, có thể lấy ID từ `data.user.id` khi đăng nhập với tài khoản mẫu nhận căn. Bản hiện tại chưa có API tra danh sách tài khoản chủ nhà. Các ID dưới đây chỉ minh họa định dạng.

Với căn chưa có lịch sử gán chủ, gửi `POST /apartments/{id}/ownership-assignments`.

```json
{
  "homeownerAccountId": "4",
  "reason": "Bàn giao căn hộ"
}
```

Khi chuyển chủ, gọi `GET /apartments/{id}` bằng quyền `ADMIN` để lấy `data.currentOwnership.assignmentId`. Gửi giá trị đó làm `expectedAssignmentId` trong `POST /apartments/{id}/ownership-transfers`.

```json
{
  "expectedAssignmentId": "17",
  "homeownerAccountId": "4",
  "reason": "Bàn giao cho chủ mới"
}
```

Cả hai thao tác cần `reason` dài 1–500 ký tự sau khi bỏ khoảng trắng ở hai đầu. Response `201` chứa ID lần gán mới trong `data.id`. Chuyển chủ còn trả `data.previousAssignmentId`. Sau khi thành công, tải lại chi tiết căn và danh sách căn đang hiển thị.

## Xử lý lỗi ở frontend

Đọc `error.code` để chọn cách xử lý. `error.message` là thông báo đi kèm.

| HTTP và mã lỗi | Cách xử lý |
| --- | --- |
| `400 INVALID_INPUT`, `INVALID_APARTMENT_ID` hoặc `INVALID_JSON` | Kiểm tra dữ liệu đã nhập, ID và JSON gửi đi. |
| `401 INVALID_CREDENTIALS` khi đăng nhập | Hiển thị lỗi đăng nhập. Tài khoản bị khóa và sai thông tin đăng nhập dùng cùng mã. |
| `401 UNAUTHORIZED` ở API được bảo vệ | Yêu cầu đăng nhập lại. |
| `403 FORBIDDEN` | Báo tài khoản thiếu quyền thực hiện thao tác. |
| `404 APARTMENT_NOT_FOUND` | Kiểm tra lại danh sách căn. Với chủ nhà, một căn ngoài phạm vi quyền cũng trả `404`. |
| `409 APARTMENT_ALREADY_ASSIGNED` | Cập nhật chi tiết căn. Căn đã có lịch sử gán chủ; luồng chuyển chủ cần một lần gán đang hiệu lực. |
| `409 OWNERSHIP_CHANGED` | Tải chi tiết mới và yêu cầu người dùng xác nhận lại. Gửi `expectedAssignmentId` mới nếu tiếp tục. |
| `409 SAME_HOMEOWNER` hoặc `OWNERSHIP_PERIOD_CONFLICT` | Yêu cầu chọn tài khoản khác nếu trùng chủ; tải lại chi tiết và báo ban quản lý nếu xung đột khoảng hiệu lực vẫn còn. |
| `413 PAYLOAD_TOO_LARGE` | Các endpoint `POST` hiện giới hạn JSON ở 8 KB. Kiểm tra lại dữ liệu gửi đi. |
| `422 INVALID_HOMEOWNER` | Kiểm tra ID và chọn tài khoản chủ nhà đang hoạt động. |
| `500 INTERNAL_ERROR` | Báo lỗi hệ thống. Nếu một lệnh ghi gặp lỗi hoặc timeout, tải lại trạng thái trước khi thử lại. |
