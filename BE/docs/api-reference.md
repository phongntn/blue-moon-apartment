# Tra cứu request và response của Blue Moon API

| Nghiệp vụ | Tra cứu |
| --- | --- |
| Phiên đăng nhập, tài khoản | [Xác thực](#xác-thực-và-phiên-đăng-nhập) · [Tài khoản](#tài-khoản-chủ-nhà) |
| Căn hộ và cư trú | [Căn hộ và gán chủ](#căn-hộ-và-gán-chủ) · [Cư trú](#cư-trú) |
| Phí, chỉ số, hóa đơn, giao dịch | [Biểu phí](#biểu-phí) · [Chỉ số điện nước](#chỉ-số-điện-nước) · [Hóa đơn](#hóa-đơn) · [Thanh toán](#thanh-toán) |
| Phản ánh và thông báo | [Phản ánh](#phản-ánh) · [Thông báo](#thông-báo) |
| Thiết bị và gửi xe | [Thiết bị](#thiết-bị) · [Gửi xe](#gửi-xe) |

[Hướng dẫn tích hợp theo luồng](api-guide.md) giải thích thứ tự gọi API. [OpenAPI](../contracts/openapi.yaml) là contract dùng cho công cụ và client.

## Cách đọc tài liệu

- Nối path ghi ở từng mục với base URL `http://127.0.0.1:3000/api/v1` khi gọi từ máy chạy backend. Thay `{id}` và các tham số trong ngoặc nhọn bằng ID lấy từ API hoặc dữ liệu thử. `/health` nằm ngoài tiền tố `/api/v1`.
- Với endpoint cần đăng nhập, gửi `Authorization: Bearer <accessToken>`. Với request có body JSON, gửi `Content-Type: application/json`. Dùng đúng role và phạm vi căn hộ ghi ở từng mục.
- `data` chứa object ở endpoint chi tiết hoặc ghi dữ liệu, và mảng `[]` ở endpoint danh sách. `204` trả body rỗng. `null` là một giá trị được trả về, còn trường bị bỏ khỏi response sẽ vắng trong JSON. Các endpoint bên dưới ghi rõ ngoại lệ.
- ID là chuỗi số dương, ví dụ `"42"`. Ngày dùng `YYYY-MM-DD`, kỳ hóa đơn hoặc vé tháng dùng `YYYY-MM`, thời điểm trả dạng ISO 8601 UTC. Tiền trả về dưới dạng chuỗi số đồng, ví dụ `"150000"`. Đơn giá và số đo dùng định dạng thập phân ghi riêng ở từng nhóm.
- ID và thời điểm trong ví dụ dùng để minh họa. Khi gọi thử, lấy ID từ response thực tế và chọn ngày phù hợp với điều kiện của endpoint.

### Lỗi dùng chung

| HTTP | `error.code` | Cách xử lý |
| --- | --- | --- |
| `400` | `INVALID_JSON`, `INVALID_INPUT` hoặc mã lỗi đầu vào riêng | Kiểm tra cú pháp và fields đã gửi. Dùng `error.fields[]` nếu có để đánh dấu ô cần sửa. |
| `401` | `UNAUTHORIZED` trên endpoint cần Bearer token | Xử lý theo [luồng gia hạn phiên](api-guide.md#khi-api-trả-401). Login và refresh có mã lỗi riêng. |
| `403` | `FORBIDDEN` hoặc mã thiếu quyền riêng | Kiểm tra vai trò hoặc phạm vi dữ liệu. |
| `404` | Theo endpoint | Kiểm tra ID. Một số API cũng trả `404` khi đối tượng nằm ngoài phạm vi xem. |
| `409` | Theo endpoint | Đọc `error.code` để nhận biết trùng dữ liệu hay trạng thái đã thay đổi. |
| `413` | `PAYLOAD_TOO_LARGE` | Rút gọn JSON. Giới hạn là 64 KiB cho thông báo, 16 KiB cho thanh toán và phản ánh, 8 KiB cho các nhóm còn lại có JSON body. |
| `500` | `INTERNAL_ERROR` | Báo lỗi hệ thống. Với thao tác ghi, kiểm tra lại trạng thái trước khi gửi lại. |

Response lỗi có `error.code` để client phân nhánh, `error.message` để đọc và `error.fields` khi lỗi gắn với trường cụ thể.

<!-- example: POST /apartments/{apartmentId}/utility-readings response 400 -->
```json
{
  "error": {
    "code": "INVALID_INPUT",
    "message": "Utility reading details are invalid.",
    "fields": [{ "field": "currentReading", "reason": "BELOW_PREVIOUS_READING" }]
  }
}
```

### `GET /health`

Công khai, dùng URL `http://127.0.0.1:3000/health`. Không cần query hoặc body. API trả `200` với `{"status":"ok","database":"connected"}` khi đọc được PostgreSQL, hoặc `503` với `{"status":"unavailable","database":"disconnected"}` khi truy vấn thất bại. Response này trả trực tiếp, ngoài cấu trúc `data`/`error` của API nghiệp vụ.

## Xác thực và phiên đăng nhập

`User` là hồ sơ gồm `id` (ID dạng chuỗi), `username` (tên đăng nhập), `displayName` (tên hiển thị) và `role` (mã vai trò, ví dụ `ADMIN`, `HOMEOWNER`, `TECHNICIAN` hoặc `GUARD`).

| Field của `SessionTokens` | Kiểu | Cách dùng |
| --- | --- | --- |
| `accessToken` | Chuỗi JWT | Gửi dưới dạng Bearer token khi gọi API cần đăng nhập. |
| `expiresIn` | Số nguyên | Thời hạn access token tính bằng giây, hiện là `900`. |
| `refreshToken` | Chuỗi base64url 43 ký tự | Dùng trong body của API gia hạn hoặc đăng xuất. |
| `refreshTokenExpiresAt` | Chuỗi thời điểm UTC | Mốc hết hạn của refresh token hiện tại nếu phiên chưa được gia hạn. |
| `user` | `User` | Hồ sơ của tài khoản đang đăng nhập. |

### `POST /auth/login`

- **Quyền.** Công khai.

- **Request.** Body JSON, cả hai field đều bắt buộc.

| Field | Kiểu | Quy tắc |
| --- | --- | --- |
| `username` | Chuỗi | Tối đa 100 ký tự sau khi chuẩn hóa. Backend bỏ khoảng trắng hai đầu và đổi thành chữ thường. |
| `password` | Chuỗi | Có ít nhất một ký tự, tối đa 72 byte UTF-8. Giữ nguyên khoảng trắng trong mật khẩu. |

Ví dụ body đăng nhập. Giá trị mật khẩu chỉ dùng để minh họa.

<!-- example: POST /auth/login request -->
```json
{
  "username": "hung",
  "password": "MAT_KHAU_CUA_TAI_KHOAN"
}
```

- **Response `200`.** JSON có `data` là `SessionTokens`. Mỗi lần đăng nhập thành công tạo một phiên.

Ví dụ response đăng nhập. Hai token bên dưới là giá trị minh họa.

<!-- example: POST /auth/login response 200 -->
```json
{
  "data": {
    "accessToken": "example-access-token",
    "expiresIn": 900,
    "refreshToken": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
    "refreshTokenExpiresAt": "2026-12-15T03:00:00.000Z",
    "user": {
      "id": "4",
      "username": "hung",
      "displayName": "Hùng mẫu",
      "role": "HOMEOWNER"
    }
  }
}
```

- **Lỗi.** `400 INVALID_INPUT` khi thiếu thông tin hoặc sai dạng. `401 INVALID_CREDENTIALS` khi sai thông tin, tài khoản không tồn tại hoặc đã bị khóa.

### `POST /auth/refresh`

- **Quyền.** Công khai, xác thực bằng refresh token trong body.

- **Request.** `refreshToken` bắt buộc, là chuỗi base64url 43 ký tự lấy từ lần đăng nhập hoặc gia hạn thành công gần nhất.

- **Response `200`.** JSON có `data` là `SessionTokens` mới. Lưu cả hai token vừa nhận. Phiên hết hạn sau 7 ngày không gia hạn và tối đa 30 ngày kể từ lúc đăng nhập.

- **Lỗi.** `400 INVALID_INPUT` khi token thiếu hoặc sai định dạng. `401 INVALID_REFRESH_TOKEN` khi token không còn dùng được. Dùng lại token đã xoay và còn được nhận diện sẽ thu hồi phiên đã cấp token. Với hai yêu cầu đồng thời cùng token, một yêu cầu trả `200` và yêu cầu kia trả `401`. Khi cả hai kết thúc, cặp token vừa trả cũng hết hiệu lực.

### `POST /auth/logout`

- **Quyền.** Công khai, xác thực bằng refresh token trong body.

- **Request.** `refreshToken` bắt buộc, là chuỗi base64url 43 ký tự. Gửi refresh token của phiên cần đăng xuất.

- **Response `204`.** Body rỗng. Backend thu hồi đúng phiên đã cấp token. Token đúng định dạng nhưng đã hết hiệu lực vẫn nhận `204`.

- **Lỗi.** `400 INVALID_INPUT` khi token thiếu hoặc sai định dạng.

### `GET /me`

- **Quyền.** Tài khoản có Bearer token hợp lệ.

- **Request.** Chỉ cần header xác thực.

- **Response `200`.** JSON có `data` là `User` của phiên hiện tại.

<!-- example: GET /me response 200 -->
```json
{
  "data": {
    "id": "4",
    "username": "hung",
    "displayName": "Hùng mẫu",
    "role": "HOMEOWNER"
  }
}
```

- **Lỗi.** `401 UNAUTHORIZED` khi thiếu Bearer token, token hết hạn hoặc phiên đã bị thu hồi.

## Tài khoản

### `GET /accounts`

- **Quyền.** `ADMIN`, cần Bearer token.
- **Request.** Không có body. Mỗi query parameter tùy chọn và chỉ được gửi một lần.

| Query | Kiểu | Quy tắc |
| --- | --- | --- |
| `role` | Chuỗi | `ADMIN`, `HOMEOWNER`, `TECHNICIAN` hoặc `GUARD`. |
| `status` | Chuỗi | `ACTIVE`, `LOCKED` hoặc `INACTIVE`. |
| `q` | Chuỗi | Tìm một phần của username, tên hiển thị hoặc email, không phân biệt hoa thường. Bỏ khoảng trắng hai đầu và bỏ qua nếu rỗng. Tối đa 100 ký tự sau khi trim. |
| `page` | Số nguyên | Bắt đầu từ `1`, mặc định `1`. |
| `pageSize` | Số nguyên | Từ `1` đến `100`, mặc định `20`. |

Ví dụ `GET /api/v1/accounts?role=HOMEOWNER&status=ACTIVE&q=lan&page=1&pageSize=20`.

- **Response `200`.** `data` chỉ gồm `id` dạng chuỗi, `username`, `displayName`, `role` và `status`. Kết quả xếp theo `displayName`, sau đó theo ID số tăng dần. `meta.total` đếm mọi tài khoản khớp bộ lọc. Trang vượt kết quả trả `data: []` và vẫn trả `meta.total` của bộ lọc. Response có `Cache-Control: no-store`.

<!-- example: GET /accounts response 200 -->
```json
{
  "data": [
    { "id": "5", "username": "lan", "displayName": "Lan", "role": "HOMEOWNER", "status": "ACTIVE" }
  ],
  "meta": { "page": 1, "pageSize": 20, "total": 1 }
}
```

- **Lỗi.** `400 INVALID_INPUT` nếu bộ lọc không hợp lệ, tham số bị lặp, hoặc số dòng bỏ qua `(page - 1) * pageSize` vượt `2147483647`. `401 UNAUTHORIZED` khi thiếu token hoặc phiên hết hiệu lực. `403 FORBIDDEN` khi tài khoản có phiên hợp lệ và thiếu quyền `ADMIN`.

### `POST /accounts`

- **Quyền.** `ADMIN`.

- **Request.** Body JSON.

| Field | Kiểu | Bắt buộc | Quy tắc |
| --- | --- | --- | --- |
| `username` | Chuỗi | Có | 1–100 ký tự, chuẩn hóa thành chữ thường. |
| `displayName` | Chuỗi | Có | 1–150 ký tự. |
| `email` | Chuỗi | Có | Email hợp lệ, tối đa 254 ký tự, chuẩn hóa thành chữ thường. |
| `password` | Chuỗi | Có | Ít nhất 12 ký tự và tối đa 72 byte UTF-8. |
| `phoneNumber` | Chuỗi | Tùy chọn | 1–30 ký tự khi gửi. |

Backend bỏ khoảng trắng hai đầu của `username`, `displayName`, `email` và `phoneNumber`.

- **Response `201`.** `data` gồm `id`, `username`, `displayName`, `role` luôn là `HOMEOWNER` và `status` là `ACTIVE`. Lấy `data.id` để gán căn.

- **Lỗi.** `400 INVALID_INPUT` nếu field sai. `409 ACCOUNT_ALREADY_EXISTS` nếu trùng username hoặc email.

### `PATCH /accounts/{id}/status`

- **Quyền.** `ADMIN`.

- **Request.** `id` trên path là ID của tài khoản `HOMEOWNER`. Body chỉ có field bắt buộc `status` với giá trị `"LOCKED"` hoặc `"ACTIVE"`.

- **Response `200`.** `data` gồm `id`, `username`, `displayName`, `role: "HOMEOWNER"` và trạng thái yêu cầu trong `status`. Gửi lại trạng thái hiện tại vẫn trả `200`. Khi khóa, các phiên bị thu hồi. Khi mở khóa, chủ nhà đăng nhập lại để nhận phiên mới.

- **Lỗi.** `400 INVALID_INPUT` khi ID hoặc trạng thái sai. `404 ACCOUNT_NOT_FOUND` khi tài khoản không tồn tại hoặc sai vai trò. `409 ACCOUNT_STATUS_CONFLICT` nếu tài khoản đang `INACTIVE`.

## Căn hộ và gán chủ

| Field của `ApartmentSummary` | Kiểu | Ý nghĩa |
| --- | --- | --- |
| `id` | Chuỗi ID | Dùng trong path. |
| `apartmentNumber` | Chuỗi | Mã căn hiển thị, ví dụ `A101`. |
| `floorNumber` | Số nguyên | Tầng của căn. |
| `area` | Chuỗi thập phân | Diện tích m² với hai chữ số sau dấu chấm. |

Dữ liệu một lần gán có `id` (ID lần gán), `apartmentId`, `homeownerAccountId`, `createdByAccountId` (ID Admin thao tác), `effectiveFrom` (thời điểm bắt đầu), `effectiveUntil` (`null` cho lần gán mới) và `reason` (lý do). Các ID là chuỗi.

### `GET /apartments`

- **Quyền.** `ADMIN` thấy toàn bộ. `HOMEOWNER` chỉ thấy căn đang được gán hiệu lực cho tài khoản.

- **Request.** Chỉ cần header xác thực.

- **Response `200`.** `data` là mảng `ApartmentSummary`, sắp theo mã căn. Chủ nhà chưa được gán căn nhận `{"data":[]}`.

### `GET /apartments/{id}`

- **Quyền.** `ADMIN`, hoặc `HOMEOWNER` đang được gán căn đó.

- **Request.** `id` bắt buộc trên path, lấy từ `data[].id` của API danh sách.

- **Response `200`.** `data` có các field của `ApartmentSummary` và thêm `bedroomCount` (số nguyên hoặc `null`), `saleStatus` (`UNSOLD` hoặc `SOLD`) và `handoverStatus` (`NOT_HANDED_OVER` hoặc `HANDED_OVER`). Với `ADMIN`, `currentOwnership` là object gồm `assignmentId`, `homeownerAccountId` hoặc là `null` khi chưa có lần gán đang hiệu lực. Response dành cho `HOMEOWNER` bỏ field `currentOwnership`.

- **Lỗi.** `400 INVALID_APARTMENT_ID` khi ID sai. `404 APARTMENT_NOT_FOUND` khi căn không tồn tại hoặc ngoài phạm vi.

### `POST /apartments/{id}/ownership-assignments`

- **Quyền.** `ADMIN`. Căn còn đủ điều kiện nếu chưa từng có lịch sử gán chủ.

- **Request.** `id` bắt buộc trên path. Body có `homeownerAccountId` (chuỗi ID của tài khoản `HOMEOWNER` đang `ACTIVE`) và `reason` (chuỗi 1–500 ký tự sau khi trim). Cả hai đều bắt buộc.

- **Response `201`.** `data` là lần gán vừa tạo, gồm các field của một lần gán nêu đầu mục. Chủ mới có quyền xem căn sau khi gán thành công.

- **Lỗi.** `400 INVALID_APARTMENT_ID` hoặc `INVALID_INPUT`. `404 APARTMENT_NOT_FOUND` khi căn không tồn tại. `409 APARTMENT_ALREADY_ASSIGNED` khi căn đã có lịch sử gán. `422 INVALID_HOMEOWNER` nếu chủ nhà không tồn tại, sai vai trò hoặc không hoạt động.

### `POST /apartments/{id}/ownership-transfers`

- **Quyền.** `ADMIN`.

- **Request.** `id` bắt buộc trên path. Các field trong body đều bắt buộc.

| Field | Kiểu | Lấy giá trị ở đâu |
| --- | --- | --- |
| `expectedAssignmentId` | Chuỗi ID | `data.currentOwnership.assignmentId` từ chi tiết căn mà Admin đang xem. |
| `homeownerAccountId` | Chuỗi ID | ID tài khoản `HOMEOWNER` đang `ACTIVE` sẽ nhận căn. |
| `reason` | Chuỗi | Lý do chuyển chủ, 1–500 ký tự sau khi trim. |

Ví dụ body chuyển căn sang tài khoản `"7"`.

<!-- example: POST /apartments/{id}/ownership-transfers request -->
```json
{
  "expectedAssignmentId": "17",
  "homeownerAccountId": "7",
  "reason": "Bàn giao căn hộ cho chủ mới."
}
```

- **Response `201`.** `data` là lần gán mới, gồm các field của một lần gán và `previousAssignmentId` (ID lần gán đã kết thúc). Ngay sau khi chuyển, chủ cũ mất quyền đối với căn vừa chuyển, chủ mới có quyền đối với căn đó.

<!-- example: POST /apartments/{id}/ownership-transfers response 201 -->
```json
{
  "data": {
    "id": "44",
    "previousAssignmentId": "17",
    "apartmentId": "101",
    "homeownerAccountId": "7",
    "createdByAccountId": "1",
    "effectiveFrom": "2026-12-03T07:00:00.000Z",
    "effectiveUntil": null,
    "reason": "Bàn giao căn hộ cho chủ mới."
  }
}
```

- **Lỗi.** `400 INVALID_APARTMENT_ID` hoặc `INVALID_INPUT`. `404 APARTMENT_NOT_FOUND` khi căn không tồn tại. `409 OWNERSHIP_CHANGED` khi lần gán hiện tại thiếu hoặc đã đổi, `SAME_HOMEOWNER` khi chọn chính chủ hiện tại, hoặc `OWNERSHIP_PERIOD_CONFLICT` khi mốc chuyển xung đột với lịch sử. Nếu lần gán đã đổi, tải lại chi tiết căn trước khi thử lại. `422 INVALID_HOMEOWNER` nếu người nhận không hợp lệ.

## Cư trú

| Model | Field trả về |
| --- | --- |
| `Resident` | `id` (chuỗi ID), `fullName` (chuỗi), `phoneNumber` (chuỗi hoặc `null`). |
| `Residency` | `id` và `apartmentId` (chuỗi ID), `moveInDate` (`YYYY-MM-DD`), `moveOutDate` (`YYYY-MM-DD` hoặc `null`), `residencyType` (chuỗi) và `resident` (`Resident` hoặc `null` tùy phạm vi xem). |

### `GET /apartments/{apartmentId}/residencies`

- **Quyền.** `ADMIN`, hoặc `HOMEOWNER` đang được gán căn đó.

- **Request.** `apartmentId` bắt buộc trên path. Query `scope` tùy chọn nhận `current` mặc định hoặc `all`. `current` lấy lượt đã bắt đầu và chưa đến ngày ra ở theo ngày Việt Nam. `all` gồm cả lịch sử.

- **Response `200`.** `data` là mảng `Residency`, sắp theo ngày vào ở rồi ID giảm dần. Khi chủ nhà xem lượt cư trú hết hiệu lực, field `resident` trả `null`.

- **Lỗi.** `400 INVALID_INPUT` nếu ID hoặc `scope` sai. `404 APARTMENT_NOT_FOUND` khi căn không tồn tại hoặc ngoài phạm vi.

### `POST /apartments/{apartmentId}/residencies`

- **Quyền.** `ADMIN`.

- **Request.** `apartmentId` bắt buộc trên path. Trong body, gửi đúng một trong `residentId` và `resident`. Luôn gửi cả `moveInDate` và `residencyType`.

| Field | Kiểu | Quy tắc |
| --- | --- | --- |
| `residentId` | Chuỗi ID | Dùng hồ sơ cư dân đã có. |
| `resident` | Object | Tạo mới. `fullName` bắt buộc, 1–150 ký tự. `phoneNumber` tùy chọn, 1–30 ký tự khi gửi. |
| `moveInDate` | Chuỗi `YYYY-MM-DD` | Ngày vào ở, không sau ngày hiện tại tại Việt Nam. |
| `residencyType` | Chuỗi | 1–50 ký tự sau khi trim, ví dụ `PERMANENT`. |

Ví dụ khi đã có hồ sơ cư dân.

<!-- example: POST /apartments/{apartmentId}/residencies request -->
```json
{
  "residentId": "18",
  "moveInDate": "2026-12-03",
  "residencyType": "PERMANENT"
}
```

- **Response `201`.** `data` là `Residency` vừa tạo, có `moveOutDate: null` và `resident` là thông tin cư dân.

- **Lỗi.** `400 INVALID_INPUT` khi ngày hoặc body sai. `404 APARTMENT_NOT_FOUND` hoặc `RESIDENT_NOT_FOUND`. `409 RESIDENCY_PERIOD_CONFLICT` nếu thời gian chồng với lượt khác của cùng cư dân.

### `PATCH /apartments/{apartmentId}/residents/{residentId}`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` được gán căn. Cư dân phải đang ở tại căn.

- **Request.** `apartmentId` là ID căn, `residentId` là ID hồ sơ cư dân. Cả hai đều bắt buộc trên path. Gửi ít nhất một field trong body. `fullName` là chuỗi 1–150 ký tự. `phoneNumber` là chuỗi 1–30 ký tự hoặc `null` để xóa số điện thoại. Field bỏ qua giữ giá trị hiện tại.

- **Response `200`.** `data` là `Resident` sau khi lưu.

- **Lỗi.** `400 INVALID_INPUT` khi body rỗng, sai field hoặc ID sai. `404 APARTMENT_NOT_FOUND` nếu căn ngoài phạm vi hoặc không tồn tại. `404 RESIDENT_NOT_FOUND` nếu cư dân không tồn tại hoặc đã rời căn.

### `PATCH /apartments/{apartmentId}/residencies/{residencyId}/move-out`

- **Quyền.** `ADMIN`.

- **Request.** `apartmentId` và `residencyId` là ID căn và ID lượt cư trú. Cả hai đều bắt buộc trên path. Body gồm `moveOutDate` bắt buộc, kiểu chuỗi `YYYY-MM-DD`, sau ngày vào ở và không sau ngày hiện tại tại Việt Nam.

- **Response `200`.** `data` là `Residency` với ngày ra ở đã lưu. Bản ghi vẫn có trong lịch sử.

- **Lỗi.** `400 INVALID_INPUT` khi sai ID hoặc ngày ra ở. `404 APARTMENT_NOT_FOUND` nếu căn không tồn tại, hoặc `RESIDENCY_NOT_FOUND` nếu lượt cư trú không thuộc căn. `409 RESIDENCY_ALREADY_ENDED` nếu lượt đã kết thúc, hoặc `RESIDENCY_PERIOD_CONFLICT` nếu mốc ngày xung đột.

## Biểu phí

**Fields trong một đơn giá (`FeeRate`)**

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `unit` | ID đơn giá và chuỗi đơn vị, ví dụ `kWh`. |
| `unitPrice` | Giá mỗi đơn vị, trả dạng chuỗi có 4 chữ số thập phân. |
| `effectiveFrom` | Ngày bắt đầu áp dụng, dạng `YYYY-MM-DD`. |
| `effectiveUntil` | Ngày đầu tiên ngừng áp dụng, hoặc `null` khi còn mở. |

### `GET /fee-types`

- **Quyền.** `ADMIN`, `HOMEOWNER`.
- **Request.** Gọi trực tiếp, body để trống.
- **Response `200`.** `data[]` chứa `id`, `code`, `name`, `description` (có thể `null`), `status` (`ACTIVE` hoặc `INACTIVE`), `currentRate` và `rates[]`. Hai field cuối dùng cấu trúc `FeeRate`. `currentRate` áp dụng cho kỳ hiện tại theo giờ Việt Nam và có thể là `null`. `rates[]` là toàn bộ lịch sử đơn giá.

### `POST /fee-types/{feeTypeId}/rates`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `feeTypeId`. Gửi JSON với các field dưới đây.

| Field | Kiểu | Bắt buộc | Quy tắc |
| --- | --- | --- | --- |
| `unitPrice` | Chuỗi số hoặc số | Có | Không âm, tối đa 14 chữ số phần nguyên và 4 chữ số thập phân. |
| `effectiveFrom` | Ngày `YYYY-MM-DD` | Có | Ngày 1 của tháng, sau mốc bắt đầu của đơn giá đang mở nếu có. |
| `unit` | Chuỗi, tối đa 50 ký tự | Khi tạo đơn giá đầu tiên | Với lần sau, bỏ qua hoặc gửi cùng đơn vị đang dùng. |

- **Response.** `201` tạo đơn giá và kết thúc đơn giá đang mở tại cùng mốc. `200` khi gửi lại đúng thay đổi đã lưu. Cả hai trả `data` là một `FeeRate`.
- **Lỗi.** `400 INVALID_INPUT` cho dữ liệu không hợp lệ, `404 FEE_TYPE_NOT_FOUND`, `409 RATE_PERIOD_CONFLICT` khi mốc mới xung đột và `409 RATE_PERIOD_INVOICED` khi đã có hóa đơn phát hành dùng loại phí này từ kỳ muốn đổi.

Ví dụ request đổi đơn giá điện đã có đơn vị.

<!-- example: POST /fee-types/{feeTypeId}/rates request -->
```json
{"unitPrice":"4000","effectiveFrom":"2027-01-01"}
```

Ví dụ response `201`.

<!-- example: POST /fee-types/{feeTypeId}/rates response 201 -->
```json
{"data":{"id":"9","unit":"kWh","unitPrice":"4000.0000","effectiveFrom":"2027-01-01","effectiveUntil":null}}
```

## Chỉ số điện nước

**Fields trong một chỉ số (`UtilityReading`)**

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `apartmentId` | ID bản ghi và ID căn hộ. |
| `utilityType`, `unit` | `ELECTRICITY` dùng `kWh`, `WATER` dùng `m3`. |
| `period` | Kỳ dạng `YYYY-MM`. |
| `previousReading`, `currentReading`, `consumption` | Chỉ số kỳ trước, kỳ này và lượng tiêu thụ. Cả ba trả dạng chuỗi có 3 chữ số thập phân. |
| `note`, `recordedBy`, `recordedAt` | Ghi chú có thể `null`, người ghi gồm `id` và `displayName`, thời điểm ghi. |
| `locked` | Boolean. `true` khi chỉ số đã nằm trong hóa đơn `ISSUED`. |
| `charge` | Tiền tạm tính gồm `feeRateId`, `unitPrice` và `amount`. `null` khi kỳ chưa có đơn giá. |

### `GET /apartments/{apartmentId}/utility-readings`

- **Quyền.** `ADMIN` xem mọi căn. `HOMEOWNER` xem căn đang được gán cho mình.
- **Request.** Path bắt buộc `apartmentId`. Query tùy chọn `utilityType` (`ELECTRICITY` hoặc `WATER`), `from` và `to` (hai đầu khoảng kỳ, dạng `YYYY-MM`). Body để trống.
- **Response `200`.** `data[]` gồm các `UtilityReading`, kỳ mới nhất trước.
- **Lỗi.** `400 INVALID_INPUT` cho ID hoặc bộ lọc lỗi. `404 APARTMENT_NOT_FOUND` khi căn không tồn tại hoặc nằm ngoài quyền hiện tại.

### `POST /apartments/{apartmentId}/utility-readings`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `apartmentId`. Gửi JSON với các field dưới đây.

| Field | Kiểu | Bắt buộc | Quy tắc |
| --- | --- | --- | --- |
| `utilityType` | Enum `ELECTRICITY`, `WATER` | Có | Loại dịch vụ cần ghi chỉ số. |
| `period` | Chuỗi `YYYY-MM` | Có | Tối đa là kỳ hiện tại theo giờ Việt Nam. |
| `currentReading` | Chuỗi số hoặc số | Có | Không âm, tối đa 15 chữ số phần nguyên và 3 chữ số thập phân. Phải lớn hơn hoặc bằng `previousReading`. |
| `previousReading` | Chuỗi số hoặc số | Khi ghi lần đầu cho căn và dịch vụ | Cùng giới hạn với `currentReading`. Các lần sau, bỏ qua để lấy chỉ số mới của kỳ gần nhất trước đó. |
| `note` | Chuỗi tối đa 500 ký tự hoặc `null` | Khi nhập `previousReading` khác chỉ số kỳ trước | Ví dụ ghi lý do thay đồng hồ. Người ghi được lấy từ phiên đăng nhập. |

- **Response.** `201` khi tạo. `200` khi gửi lại cùng `currentReading` và, nếu có gửi, cùng `previousReading`. Cả hai trả `data` là một `UtilityReading`.
- **Lỗi.** `404 APARTMENT_NOT_FOUND`. `409 READING_ALREADY_EXISTS` khi kỳ đã có chỉ số khác và `409 LATER_READING_EXISTS` khi đã ghi kỳ sau. Cả hai trả `fields[].field = "period"`. Các lỗi về chỉ số đầu kỳ, thiếu ghi chú hoặc kỳ tương lai trả `400 INVALID_INPUT`.

Ví dụ request ghi kỳ tháng 7 sau khi đã có chỉ số tháng 6.

<!-- example: POST /apartments/{apartmentId}/utility-readings request -->
```json
{"utilityType":"ELECTRICITY","period":"2026-07","currentReading":"1610.5"}
```

Ví dụ response `201` khi kỳ trước có chỉ số `1430.500` và tháng 7 dùng đơn giá `3800.0000`.

<!-- example: POST /apartments/{apartmentId}/utility-readings response 201 -->
```json
{
  "data": {
    "id": "41",
    "apartmentId": "2",
    "utilityType": "ELECTRICITY",
    "period": "2026-07",
    "unit": "kWh",
    "previousReading": "1430.500",
    "currentReading": "1610.500",
    "consumption": "180.000",
    "note": null,
    "recordedBy": {"id":"1","displayName":"Admin"},
    "recordedAt": "2026-07-31T08:30:00.000Z",
    "locked": false,
    "charge": {"feeRateId":"5","unitPrice":"3800.0000","amount":"684000"}
  }
}
```

### `PATCH /apartments/{apartmentId}/utility-readings/{readingId}`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `apartmentId` và `readingId`. Gửi ít nhất một field trong `currentReading`, `previousReading`, `note` theo kiểu và ràng buộc như lúc tạo. `note: null` xóa ghi chú khi quy tắc chỉ số cho phép.
- **Response `200`.** `data` là `UtilityReading` sau sửa. Nếu kỳ kế tiếp đang nối chỉ số kỳ này, cập nhật `currentReading` có thể chỉnh cả chỉ số cũ của kỳ kế tiếp.
- **Lỗi.** `404 APARTMENT_NOT_FOUND` hoặc `READING_NOT_FOUND`. `409 READING_LOCKED` khi chỉ số đã vào hóa đơn phát hành, `NEXT_READING_LOCKED` khi kỳ nối tiếp đã vào hóa đơn phát hành, `ABOVE_NEXT_READING` khi chỉ số mới vượt chỉ số kỳ kế tiếp.

## Hóa đơn

**Fields dùng ở danh sách và chi tiết hóa đơn**

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `invoiceNumber` | ID và số hóa đơn. Hóa đơn căn hộ do API tạo có dạng `HD-YYYYMM-<mã căn>`. |
| `apartmentId`, `apartmentNumber`, `period` | ID và mã căn có thể `null`. Kỳ dạng `YYYY-MM`. |
| `status` | Trạng thái tài liệu `DRAFT`, `ISSUED` hoặc `CANCELLED`. |
| `issuedAt`, `issuedBy`, `dueDate` | Thời điểm phát hành, người phát hành (`id`, `displayName`) và hạn thanh toán (`YYYY-MM-DD`). Hai field phát hành có thể `null`. |
| `totalAmount`, `paidAmount` | Tổng hóa đơn và tổng tiền từ giao dịch `SUCCEEDED`. |
| `outstandingAmount`, `pendingAmount`, `payableAmount` | Còn nợ, đang giữ bởi giao dịch `PENDING` chưa hết hạn và số tiền tối đa có thể đưa vào giao dịch mới. `payableAmount` bằng còn nợ trừ khoản giữ, tối thiểu 0. |
| `paymentStatus` | Tình trạng thu tiền `NOT_PAYABLE`, `UNPAID`, `PARTIALLY_PAID`, `PAID` hoặc `OVERPAID`. |
| `lines[]` | Có trong chi tiết. Mỗi dòng có `id`, `feeCode`, `feeName`, `description`, `quantity`, `unit`, `unitPrice`, `amount`, `utilityReadingId` (có thể `null`). |

Các field tiền trả dạng chuỗi số nguyên VND. Trong dòng phí, `quantity` có 3 chữ số thập phân và `unitPrice` có 4 chữ số thập phân.

### `GET /apartments/{apartmentId}/invoice-preview`

- **Quyền.** `ADMIN`.
- **Request.** Path `apartmentId` và query `period` dạng `YYYY-MM` đều bắt buộc. Kỳ phải từ kỳ hiện tại trở về trước. Body để trống.
- **Response `200`.** `data` gồm `apartmentId`, `apartmentNumber`, `period`, `invoiceNumber`, `issuedInvoiceId` (ID hoặc `null`), `issuable` (boolean), `missing[]`, `lines[]` và `totalAmount`. Mỗi dòng xem trước có các field của dòng phí trừ `id` và `feeName`. Mỗi phần tử trong `missing[]` gồm `feeCode` và `reason` (`READING_MISSING`, `RATE_MISSING` hoặc `AMOUNT_TOO_LARGE`). API chỉ tính xem trước. Thiếu đầu vào, số tiền vượt giới hạn, đã có hóa đơn hoặc không có dòng phí thì `issuable: false`.
- **Lỗi.** `400 INVALID_INPUT` cho kỳ hoặc ID lỗi. `404 APARTMENT_NOT_FOUND`.

Vé tháng đủ điều kiện sinh dòng `PARKING_MONTHLY`. Khi `issuedInvoiceId` có giá trị, xem trước trả dòng phí và tổng từ hóa đơn lưu sẵn.

### `POST /apartments/{apartmentId}/invoices`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `apartmentId`. Body bắt buộc `period` dạng `YYYY-MM`, tối đa là kỳ hiện tại. `dueDate` dạng `YYYY-MM-DD` là tùy chọn và không được trước hôm nay theo giờ Việt Nam. Mặc định lấy ngày 15 tháng sau kỳ, hoặc 15 ngày sau hôm nay nếu mốc đó đã qua.
- **Response.** `201` phát hành hóa đơn `ISSUED`. `200` khi hóa đơn đã phát hành và request bỏ qua `dueDate` hoặc gửi cùng hạn. Cả hai trả `data` là hóa đơn chi tiết có `lines[]`.
- **Lỗi.** `404 APARTMENT_NOT_FOUND`. `409 INVOICE_ALREADY_ISSUED` khi số hóa đơn đã được dùng mà không thể trả bản hiện có, `INVOICE_INPUT_MISSING` khi thiếu chỉ số hoặc đơn giá và `NOTHING_TO_BILL` khi kỳ không có phí áp dụng.

Ví dụ request phát hành và để backend chọn hạn thanh toán.

<!-- example: POST /apartments/{apartmentId}/invoices request -->
```json
{"period":"2026-07"}
```

### `GET /invoices`

- **Quyền.** `ADMIN` xem mọi hóa đơn. `HOMEOWNER` xem hóa đơn của căn đang được gán, kể cả hóa đơn trước thời điểm nhận căn.
- **Request.** Query tùy chọn `apartmentId`, `period` (`YYYY-MM`), `status` (`ISSUED`, `CANCELLED`, `DRAFT`). Body để trống.
- **Response `200`.** `data[]` là danh sách hóa đơn tóm tắt, kỳ mới nhất trước. Dùng endpoint chi tiết để lấy `lines[]`.
- **Lỗi.** `400 INVALID_INPUT` khi bộ lọc sai kiểu hoặc sai định dạng.

### `GET /invoices/{invoiceId}`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` đang được gán căn của hóa đơn.
- **Request.** Path bắt buộc `invoiceId`. Body để trống.
- **Response `200`.** `data` là hóa đơn chi tiết có `lines[]`.
- **Lỗi.** `400 INVALID_INPUT` nếu ID sai định dạng. `404 INVOICE_NOT_FOUND` nếu hóa đơn không có hoặc nằm ngoài quyền hiện tại.

## Thanh toán

**Fields trong một giao dịch (`Payment`)**

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `reference` | ID hệ thống và mã do client gửi để nhận diện lần thanh toán. |
| `method`, `status` | Phương thức `BANK_TRANSFER` hoặc `CASH`. Trạng thái `PENDING`, `SUCCEEDED`, `FAILED`, `CANCELLED`, `EXPIRED`. `PENDING` quá hạn được hiển thị là `EXPIRED`. |
| `amount`, `allocations[]` | Tổng tiền và từng khoản vào hóa đơn. Mỗi khoản có `invoiceId`, `invoiceNumber`, `apartmentId`, `apartmentNumber`, `period`, `amount`. ID và mã căn có thể `null`. Tiền là chuỗi số nguyên VND. |
| `initiatedBy`, `resolvedBy` | Người tạo và người xác nhận, từ chối hoặc hủy, gồm `id` và `displayName`. `resolvedBy` có thể `null`. Với chủ nhà, cả hai là `null`. |
| `initiatedAt`, `expiresAt`, `confirmedAt` | Thời điểm tạo, hạn chờ và thời điểm xác nhận. Hai field sau có thể `null`. |
| `providerReference`, `failureReason` | Mã chứng từ và lý do đóng có thể `null`. Khi chỉ có quyền trên một phần giao dịch, cả hai là `null`. |

Với chủ nhà, `allocations[]` chỉ gồm các khoản vào hóa đơn của căn đang được gán. `amount` là tổng các khoản còn nhìn thấy. Khi chuyển chủ, giao dịch vẫn giữ các khoản đã ghi. Quyền đọc, gửi lại và hủy được tính lại theo lần gán hiện hành.

### `POST /payments`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` với hóa đơn của căn đang được gán.
- **Request.** Cả ba field trong JSON đều bắt buộc.

| Field | Kiểu | Quy tắc |
| --- | --- | --- |
| `reference` | Chuỗi | Từ 8 đến 100 ký tự, gồm chữ ASCII, số, `_` hoặc `-`, ví dụ UUID. Dùng lại mã này khi gửi lại cùng giao dịch. |
| `method` | Enum | `BANK_TRANSFER` hoặc `CASH`. |
| `allocations[]` | Mảng từ 1 đến 50 phần tử | Mỗi phần tử bắt buộc có `invoiceId` và `amount` (chuỗi hoặc số nguyên dương, tối đa 16 chữ số với chuỗi). Mỗi ID hóa đơn chỉ xuất hiện một lần. Khoản tiền tối đa bằng `payableAmount` của hóa đơn `ISSUED`. |

- **Response.** `201` tạo `PENDING` và giữ khoản trong 24 giờ. `200` khi cùng người tạo gửi lại đúng nội dung, kể cả khi các request giống nhau tới đồng thời. Cả hai trả `data` là một `Payment` theo quyền hiện tại. Công nợ giảm khi quản trị viên xác nhận thành công.
- **Lỗi.** `404 PAYMENT_NOT_FOUND` khi gửi lại đúng giao dịch nhưng đã mất quyền với mọi khoản. `409 ALLOCATION_REJECTED` với lý do `INVOICE_NOT_FOUND`, `INVOICE_NOT_PAYABLE` hoặc `EXCEEDS_PAYABLE`. `409 PAYMENT_REFERENCE_USED` khi mã đã thuộc giao dịch khác.

Ví dụ request trả một phần hóa đơn qua chuyển khoản.

<!-- example: POST /payments request -->
```json
{
  "reference": "pay-202607-a102-01",
  "method": "BANK_TRANSFER",
  "allocations": [{"invoiceId":"61","amount":"300000"}]
}
```

Ví dụ response `201` của chủ nhà.

<!-- example: POST /payments response 201 -->
```json
{
  "data": {
    "id": "71",
    "reference": "pay-202607-a102-01",
    "method": "BANK_TRANSFER",
    "status": "PENDING",
    "amount": "300000",
    "initiatedBy": null,
    "initiatedAt": "2026-08-01T08:00:00.000Z",
    "expiresAt": "2026-08-02T08:00:00.000Z",
    "confirmedAt": null,
    "providerReference": null,
    "failureReason": null,
    "resolvedBy": null,
    "allocations": [
      {"invoiceId":"61","invoiceNumber":"HD-202607-A102","apartmentId":"2","apartmentNumber":"A102","period":"2026-07","amount":"300000"}
    ]
  }
}
```

### `GET /payments`

- **Quyền.** `ADMIN` xem mọi giao dịch. `HOMEOWNER` xem giao dịch có khoản phân bổ vào căn đang được gán.
- **Request.** Query `status` tùy chọn nhận `PENDING`, `SUCCEEDED`, `FAILED`, `CANCELLED` hoặc `EXPIRED`. Body để trống.
- **Response `200`.** `data[]` là danh sách `Payment` theo phạm vi, mới nhất trước. Bộ lọc `PENDING` chỉ trả các giao dịch còn thời hạn giữ. Bộ lọc `EXPIRED` gồm giao dịch đã lưu trạng thái hết hạn và các giao dịch `PENDING` đã quá hạn giữ.
- **Lỗi.** `400 INVALID_INPUT` khi `status` sai giá trị.

### `GET /payments/{paymentId}`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` còn quyền xem ít nhất một khoản phân bổ theo căn đang được gán.
- **Request.** Path bắt buộc `paymentId`. Body để trống.
- **Response `200`.** `data` là một `Payment` theo quyền hiện tại, gồm cả các khoản thuộc căn được gán sau khi giao dịch được tạo.
- **Lỗi.** `404 PAYMENT_NOT_FOUND` khi giao dịch không có hoặc ngoài phạm vi. Backend trả `400 INVALID_INPUT` nếu ID sai định dạng.

### `POST /payments/{paymentId}/confirm`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `paymentId`. Body bắt buộc `providerReference`, chuỗi từ 1 đến 150 ký tự sau khi bỏ khoảng trắng hai đầu. Dùng mã giao dịch ngân hàng hoặc số phiếu thu tiền mặt tương ứng với phương thức.
- **Response `200`.** `data` là `Payment` với `status: "SUCCEEDED"`, `confirmedAt` và `resolvedBy`. Gửi lại cùng mã trả giao dịch đã xác nhận.
- **Lỗi.** `404 PAYMENT_NOT_FOUND`. `409` gồm `PAYMENT_ALREADY_CONFIRMED` (đã dùng mã khác), `PROVIDER_REFERENCE_USED` (mã đã dùng cho giao dịch khác cùng phương thức), `PAYMENT_NOT_PENDING`, `PAYMENT_EXPIRED`, `INVOICE_NOT_PAYABLE` hoặc `EXCEEDS_OUTSTANDING`.

### `POST /payments/{paymentId}/reject`

- **Quyền.** `ADMIN`.
- **Request.** Path bắt buộc `paymentId`. Body bắt buộc `reason`, chuỗi từ 1 đến 500 ký tự sau khi bỏ khoảng trắng hai đầu.
- **Response `200`.** `data` là `Payment` với `status: "FAILED"`, lý do trong `failureReason` và khoản giữ được giải phóng. Gửi lại sau khi đã từ chối trả giao dịch hiện có.
- **Lỗi.** `404 PAYMENT_NOT_FOUND`, `409 PAYMENT_NOT_PENDING` hoặc `PAYMENT_EXPIRED`.

### `POST /payments/{paymentId}/cancel`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` đã tạo giao dịch và vẫn được gán mọi căn có khoản phân bổ trong đó.
- **Request.** Path bắt buộc `paymentId`. Body để trống.
- **Response `200`.** `data` là `Payment` với `status: "CANCELLED"`. Khoản giữ được giải phóng. Gửi lại khi vẫn đủ quyền trả giao dịch đã hủy.
- **Lỗi.** `404 PAYMENT_NOT_FOUND` khi giao dịch không có hoặc không đủ quyền hủy. `409 PAYMENT_NOT_PENDING` hoặc `PAYMENT_EXPIRED`.

## Phản ánh

`ADMIN` xem mọi phản ánh. `HOMEOWNER` xem phản ánh của các căn đang sở hữu, kể cả lịch sử trước khi nhận căn. `submittedBy` và `history[].recordedBy` ghi người thực hiện. Response giữ thông tin tác giả khi chuyển chủ.

### Fields trong response phản ánh

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `requestNumber`, `title` | Chuỗi. ID, mã phản ánh như `PA-000001` và tiêu đề. |
| `status` | `NEW`, `IN_PROGRESS`, `RESOLVED`, `REJECTED` hoặc `CANCELLED`. |
| `category` | Object gồm `id`, `code`, `name` là chuỗi. |
| `apartmentId`, `apartmentNumber` | Chuỗi hoặc `null`. |
| `submittedBy` | Object gồm `id` và `displayName` là chuỗi. |
| `submittedAt`, `lastUpdatedAt` | Thời điểm gửi và thời điểm ghi lịch sử gần nhất, dạng ISO 8601. |
| `closedAt` | Thời điểm đóng dạng ISO 8601 hoặc `null` khi còn mở. |
| `description` | Chuỗi nội dung, có trong chi tiết. |
| `history` | Mảng theo thứ tự ghi, có trong chi tiết. Mỗi phần tử có `id`, `action`, `previousStatus`, `newStatus`, `content`, `recordedAt`, `recordedBy`. |

Trong `history`, `action` là `SUBMITTED`, `STATUS_CHANGED` hoặc `REPLIED`. Ba field `previousStatus`, `newStatus` và `content` có thể là `null`. `recordedAt` là thời điểm dạng ISO 8601. `recordedBy` gồm `id`, `displayName` và `role`.

### `GET /request-categories`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER`.
- **Request.** Gọi URL trực tiếp, body rỗng.
- **Response.** `200`, `data` là mảng danh mục đang hoạt động. Mỗi phần tử có `id`, `code`, `name` là chuỗi và `description` là chuỗi hoặc `null`.

### `POST /service-requests`

- **Quyền.** `HOMEOWNER` đang sở hữu căn cần gửi phản ánh.
- **Request.** JSON có `apartmentId` và `categoryId` là ID chuỗi, `title` dài 1–250 ký tự và `description` dài 1–4000 ký tự. Cả bốn field đều bắt buộc.
- **Response.** `201`, `data` là chi tiết phản ánh `NEW`, có mã `PA-...` và dòng lịch sử `SUBMITTED`.
- **Lỗi.** `400 INVALID_INPUT` khi sai field, `403 APARTMENT_NOT_OWNED` khi căn ngoài phạm vi, `409 CATEGORY_NOT_FOUND` khi danh mục vắng mặt hoặc ngừng hoạt động.

Body mẫu.

<!-- example: POST /service-requests request -->
```json
{
  "apartmentId": "1",
  "categoryId": "1",
  "title": "Đèn hành lang không sáng",
  "description": "Đèn trước căn A101 tắt từ tối qua."
}
```

Response mẫu `201`.

<!-- example: POST /service-requests response 201 -->
```json
{
  "data": {
    "id": "12",
    "requestNumber": "PA-000012",
    "title": "Đèn hành lang không sáng",
    "status": "NEW",
    "category": { "id": "1", "code": "MAINTENANCE", "name": "Bảo trì" },
    "apartmentId": "1",
    "apartmentNumber": "A101",
    "submittedBy": { "id": "2", "displayName": "Nguyễn Văn Hùng" },
    "submittedAt": "2026-12-08T03:00:00.000Z",
    "lastUpdatedAt": "2026-12-08T03:00:00.000Z",
    "closedAt": null,
    "description": "Đèn trước căn A101 tắt từ tối qua.",
    "history": [
      {
        "id": "20",
        "action": "SUBMITTED",
        "previousStatus": null,
        "newStatus": "NEW",
        "content": null,
        "recordedAt": "2026-12-08T03:00:00.000Z",
        "recordedBy": { "id": "2", "displayName": "Nguyễn Văn Hùng", "role": "HOMEOWNER" }
      }
    ]
  }
}
```

### `GET /service-requests`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` theo phạm vi căn.
- **Request.** Query tùy chọn `status` theo các giá trị ở bảng trên, `categoryId` và `apartmentId` là ID chuỗi. Ví dụ `GET /service-requests?status=NEW&apartmentId=1`.
- **Response.** `200`, `data` là mảng phản ánh tóm tắt, từ ID mới đến cũ. Dùng API chi tiết để lấy `description` và `history`.
- **Lỗi.** `400 INVALID_INPUT` khi giá trị bộ lọc sai.

### `GET /service-requests/{requestId}`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` theo phạm vi căn.
- **Request.** `requestId` trên path, kiểu ID chuỗi và bắt buộc.
- **Response.** `200`, `data` là chi tiết gồm `description` và `history`.
- **Lỗi.** `404 REQUEST_NOT_FOUND` nếu ID không hợp lệ, không tìm thấy phản ánh hoặc căn ngoài phạm vi hiện tại.

### `POST /service-requests/{requestId}/status`

- **Quyền.** `ADMIN` chuyển `NEW → IN_PROGRESS/REJECTED` hoặc `IN_PROGRESS → RESOLVED/REJECTED`. `HOMEOWNER` hiện tại của căn có thể chuyển `NEW → CANCELLED`.
- **Request.** `requestId` bắt buộc trên path. Body JSON có `status` là trạng thái đích và `expectedStatus` là trạng thái client đang hiển thị. Cả hai bắt buộc. `note` là chuỗi tối đa 2000 ký tự, bắt buộc với `RESOLVED` hoặc `REJECTED`. Với các trạng thái còn lại, có thể bỏ hoặc gửi `null`.
- **Response.** `200`, `data` là chi tiết đã cập nhật. Gửi lại cùng thao tác vừa ghi bởi cùng tài khoản còn quyền trả `200` mà không thêm dòng lịch sử.
- **Lỗi.** `400 INVALID_INPUT`, `404 REQUEST_NOT_FOUND`, `409 STATUS_CHANGED` khi dữ liệu đã đổi hoặc `409 TRANSITION_NOT_ALLOWED` khi bước chuyển bị từ chối.

Body mẫu để chủ nhà hiện tại hủy phản ánh còn mới.

<!-- example: POST /service-requests/{requestId}/status request -->
```json
{
  "status": "CANCELLED",
  "expectedStatus": "NEW"
}
```

### `POST /service-requests/{requestId}/replies`

- **Quyền.** `ADMIN` với phản ánh còn mở.
- **Request.** `requestId` bắt buộc trên path. Body JSON có `content` bắt buộc, chuỗi dài 1–2000 ký tự.
- **Response.** `201`, `data` là chi tiết kèm dòng `REPLIED` mới trong `history`. Trạng thái giữ giá trị hiện tại.
- **Lỗi.** `400 INVALID_INPUT` khi nội dung sai, `404 REQUEST_NOT_FOUND` khi ID sai hoặc không tìm thấy, `409 REQUEST_CLOSED` khi phản ánh đã `RESOLVED`, `REJECTED` hoặc `CANCELLED`.

## Thông báo

`ADMIN` có thể xem mọi trạng thái. `HOMEOWNER` xem thông báo `PUBLISHED` còn hạn gửi cả tòa hoặc ít nhất một căn mình đang sở hữu.

### Fields để tạo hoặc sửa nội dung

| Field | Bắt buộc | Kiểu và quy tắc |
| --- | --- | --- |
| `title` | Có | Chuỗi dài 1–250 ký tự. |
| `content` | Có | Chuỗi dài 1–10000 ký tự. |
| `audience` | Có | `ALL` để gửi cả tòa, `APARTMENTS` để gửi theo căn. |
| `apartmentIds` | Khi `audience` là `APARTMENTS` | Mảng 1–500 ID chuỗi. Với `ALL`, bỏ field này khỏi body. |
| `expiresAt` | Tùy chọn | Thời điểm ISO 8601 trong tương lai. Bỏ hoặc gửi `null` để không đặt hạn. |

### Fields trong response thông báo

| Field | Kiểu và ý nghĩa |
| --- | --- |
| `id`, `title`, `content` | Chuỗi. |
| `status` | `DRAFT`, `PUBLISHED` hoặc `ARCHIVED`. |
| `audience` | `ALL` hoặc `APARTMENTS`. |
| `apartments` | Mảng `{ id, apartmentNumber }` dành cho `ADMIN`, hoặc `null` với `HOMEOWNER`. |
| `createdAt` | Thời điểm tạo dạng ISO 8601. |
| `publishedAt`, `expiresAt` | Thời điểm đăng và hết hạn, dạng ISO 8601 hoặc `null`. |
| `publishedBy` | `{ id, displayName }` của người đăng, hoặc `null` khi chưa đăng. |
| `readAt` | Lần đọc đầu của chủ nhà đăng nhập, dạng ISO 8601 hoặc `null`. Response của `ADMIN` trả `null`. |

### `GET /announcements`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` theo phạm vi nhận.
- **Request.** Query `status` tùy chọn cho `ADMIN`, nhận `DRAFT`, `PUBLISHED` hoặc `ARCHIVED`. Với `HOMEOWNER`, gọi URL danh sách trực tiếp.
- **Response.** `200`, `data` là mảng thông báo. Bản ghi chưa có `publishedAt` đứng trước, sau đó xếp theo thời điểm đăng giảm dần.
- **Lỗi.** `400 INVALID_INPUT` với field `status` khi giá trị sai hoặc `HOMEOWNER` gửi bộ lọc.

### `POST /announcements`

- **Quyền.** `ADMIN`.
- **Request.** Body JSON gồm [fields nội dung](#fields-để-tạo-hoặc-sửa-nội-dung) và `publish` kiểu boolean tùy chọn, mặc định `false`.
- **Response.** `201`, `data` là bản ghi `DRAFT`. Dùng `"publish": true` để trả bản ghi đã `PUBLISHED`.
- **Lỗi.** `400 INVALID_INPUT` khi sai field, gửi `apartmentIds` với `ALL`, có ID căn không tồn tại hoặc nhập thời điểm hết hạn đã qua.

Body mẫu để lưu bản nháp cho một căn.

<!-- example: POST /announcements request -->
```json
{
  "title": "Kiểm tra đèn hành lang",
  "content": "Kỹ thuật viên sẽ kiểm tra trong giờ hành chính.",
  "audience": "APARTMENTS",
  "apartmentIds": ["1"],
  "publish": false
}
```

### `GET /announcements/{announcementId}`

- **Quyền.** `ADMIN` hoặc `HOMEOWNER` theo phạm vi nhận.
- **Request.** `announcementId` bắt buộc trên path, kiểu ID chuỗi.
- **Response.** `200`, `data` là một thông báo. Để ghi nhận đã đọc, chủ nhà gọi thêm endpoint `/read`.
- **Lỗi.** `404 ANNOUNCEMENT_NOT_FOUND` khi ID sai, không tìm thấy hoặc thông báo ngoài phạm vi nhận.

### `PUT /announcements/{announcementId}`

- **Quyền.** `ADMIN` với thông báo `DRAFT`.
- **Request.** `announcementId` bắt buộc trên path. Body JSON gửi lại toàn bộ [fields nội dung](#fields-để-tạo-hoặc-sửa-nội-dung). Dùng endpoint `/publish` để đăng.
- **Response.** `200`, `data` là nháp đã cập nhật.
- **Lỗi.** `400 INVALID_INPUT` khi sai field hoặc có ID căn không tồn tại, `404 ANNOUNCEMENT_NOT_FOUND`, `409 ANNOUNCEMENT_NOT_DRAFT` khi thông báo đã đăng hoặc lưu trữ.

### `POST /announcements/{announcementId}/publish`

- **Quyền.** `ADMIN`.
- **Request.** `announcementId` bắt buộc trên path, body rỗng.
- **Response.** `200`, `data` có trạng thái `PUBLISHED` và thông tin `publishedAt`, `publishedBy`. Gọi lại với thông báo đã đăng trả bản ghi hiện có.
- **Lỗi.** `404 ANNOUNCEMENT_NOT_FOUND`, `409 ANNOUNCEMENT_NOT_DRAFT` khi đã lưu trữ, `409 ANNOUNCEMENT_EXPIRED` nếu giờ hết hạn của nháp đã qua.

### `POST /announcements/{announcementId}/archive`

- **Quyền.** `ADMIN`.
- **Request.** `announcementId` bắt buộc trên path, body rỗng.
- **Response.** `200`, `data` có trạng thái `ARCHIVED` và thông báo ra khỏi phạm vi đọc của chủ nhà. Gọi lại trả `200` với bản ghi hiện có.
- **Lỗi.** `404 ANNOUNCEMENT_NOT_FOUND` khi ID sai hoặc không tìm thấy.

### `POST /announcements/{announcementId}/read`

- **Quyền.** `HOMEOWNER` thuộc phạm vi nhận của thông báo.
- **Request.** `announcementId` bắt buộc trên path, body rỗng.
- **Response.** `200`, `data.readAt` là thời điểm đọc đầu tiên của tài khoản. Gọi lại giữ mốc đọc cũ.
- **Lỗi.** `404 ANNOUNCEMENT_NOT_FOUND` khi ID sai, không tìm thấy hoặc thông báo ngoài phạm vi nhận.

Response mẫu `200` cho thông báo đã đọc.

<!-- example: POST /announcements/{announcementId}/read response 200 -->
```json
{
  "data": {
    "id": "5",
    "title": "Kiểm tra đèn hành lang",
    "content": "Kỹ thuật viên sẽ kiểm tra trong giờ hành chính.",
    "status": "PUBLISHED",
    "audience": "APARTMENTS",
    "apartments": null,
    "createdAt": "2026-12-08T03:00:00.000Z",
    "publishedAt": "2026-12-08T04:00:00.000Z",
    "publishedBy": { "id": "1", "displayName": "Quản trị viên" },
    "expiresAt": null,
    "readAt": "2026-12-08T05:00:00.000Z"
  }
}
```

## Thiết bị
`FacilityStatus` gồm `OPERATIONAL`, `MAINTENANCE`, `BROKEN`, `OUT_OF_SERVICE`. `FacilityType` gồm `ELEVATOR`, `WATER_PUMP`, `GENERATOR`, `FIRE_SAFETY`, `CAMERA`, `LIGHTING`, `OTHER`.

| Field trong `Facility` | Ý nghĩa |
| --- | --- |
| `id`, `code`, `name`, `type`, `location`, `status` | ID, mã, tên, loại, vị trí và trạng thái hiện tại. |
| `installedOn`, `statusChangedAt` | Ngày lắp hoặc `null`, thời điểm đổi trạng thái mới nhất hoặc `null`. |
| `lastChange` | Dòng lịch sử mới nhất. Trả `null` cho `HOMEOWNER` hoặc khi chưa có lịch sử. |
| `history` | Có ở chi tiết và response ghi. Mảng dòng lịch sử mới nhất trước, hoặc `null` cho `HOMEOWNER` ở chi tiết. |

Một dòng lịch sử có `id`, `previousStatus` (có thể `null`), `newStatus`, `changedAt`, `note` (có thể `null`) và `changedBy` gồm `id`, `displayName`, `role`.

### `GET /facilities`

- **Quyền.** `ADMIN`, `TECHNICIAN`, `HOMEOWNER`.
- **Request.** Query tùy chọn `status` theo `FacilityStatus` và `type` theo `FacilityType`. Không cần body. Ví dụ `/facilities?type=ELEVATOR&status=OPERATIONAL`.
- **Response.** `200` với `data` là mảng `Facility`, sắp theo mã thiết bị. Danh sách bỏ trường `history`.
- **Lỗi.** `400 INVALID_INPUT` khi giá trị bộ lọc sai.

### `POST /facilities`

- **Quyền.** `ADMIN`.
- **Request.** Body bắt buộc `code` (2–50 ký tự, chữ hoa hoặc số, cho phép `_` và `-` sau ký tự đầu), `name` (tối đa 150 ký tự), `type` theo `FacilityType` và `location` (tối đa 500 ký tự). `installedOn` tùy chọn dạng ngày hoặc `null`. `status` theo `FacilityStatus`, mặc định `OPERATIONAL`. `note` là chuỗi tối đa 1.000 ký tự, bắt buộc khi trạng thái đầu là `BROKEN` hoặc `OUT_OF_SERVICE`. Với trạng thái còn lại, có thể bỏ `note` hoặc gửi `null`.
- **Response.** `201` với `data` là `Facility` kèm dòng lịch sử đầu tiên.
- **Lỗi.** `400 INVALID_INPUT`, `409 FACILITY_CODE_USED` khi mã thiết bị đã dùng.

### `GET /facilities/{facilityId}`

- **Quyền.** `ADMIN`, `TECHNICIAN`, `HOMEOWNER`.
- **Request.** Path `facilityId`. Không cần query hoặc body.
- **Response.** `200` với `data` là `Facility` kèm `history`. Chủ nhà nhận `lastChange: null` và `history: null`.
- **Lỗi.** `404 FACILITY_NOT_FOUND` khi ID sai định dạng hoặc không có thiết bị tương ứng.

### `POST /facilities/{facilityId}/status`

- **Quyền.** `ADMIN`, `TECHNICIAN`.
- **Request.** Path `facilityId`. Body bắt buộc `status` và `expectedStatus`, cả hai theo `FacilityStatus`. `expectedStatus` là trạng thái đang hiển thị. `note` là chuỗi tối đa 1.000 ký tự, bắt buộc khi chuyển sang `BROKEN` hoặc `OUT_OF_SERVICE`. Với trạng thái còn lại, có thể bỏ `note` hoặc gửi `null`.
- **Response.** `200` với `data` là `Facility` kèm lịch sử. Cùng người cập nhật gửi lại đúng lần đổi gần nhất nhận `200` và dùng lại dòng lịch sử đã ghi.
- **Lỗi.** `400 INVALID_INPUT`, `404 FACILITY_NOT_FOUND`, `409 STATUS_CHANGED` nếu cần tải lại trạng thái hoặc `409 SAME_STATUS` nếu yêu cầu giữ nguyên trạng thái hiện tại.

Ví dụ request khi kỹ thuật viên phát hiện thiết bị hỏng.

<!-- example: POST /facilities/{facilityId}/status request -->
```json
{
  "expectedStatus": "OPERATIONAL",
  "status": "BROKEN",
  "note": "Cửa thang máy không đóng được"
}
```

## Gửi xe

Đăng ký mới và ghi nhận xe vào chỉ nhận `vehicleType: CAR`. Dữ liệu lịch sử có thể trả `MOTORBIKE`. Biển số được viết hoa và bỏ khoảng trắng, dấu chấm, dấu gạch. Sau chuẩn hóa, biển số dài 5–12 ký tự chữ và số, ví dụ `30a-123.45` thành `30A12345`.

| Kiểu `data` | Fields |
| --- | --- |
| `ParkingRegistration` | `id`, `status`, `apartmentId`, `apartmentNumber`, `vehicle`, `requestedStartDate`, `submittedAt`, `reviewedAt` (thời điểm hoặc `null`), `reviewNote` (chuỗi hoặc `null`), `monthlyPasses` (mảng). `vehicle` gồm `licensePlate`, `vehicleType`, `brand`, `color`. `brand` và `color` có thể `null`. |
| Một dòng trong `monthlyPasses` | `id`, `passNumber`, `validFrom`, `validUntil`, `status` (`ACTIVE`, `SUSPENDED`, `CANCELLED`). |
| `ParkingArea` | `id`, `code`, `name`, `floor`, `vehicleType`, `status` (`ACTIVE`, `CLOSED`, `MAINTENANCE`), `capacity`, `occupied`, `available`. Ba field sức chứa là số nguyên. |
| `ParkingSession` | `id`, `licensePlate`, `vehicleType`, `areaId`, `areaCode`, `spaceCode` (chuỗi hoặc `null`), `ticket`, `monthlyPass`, `entryTime`, `exitTime`, `fee`, `collectedAmount`, `receiptNumber`. `ticket` có `code` (`MONTHLY`, `TRIP_CAR`, `TRIP_MOTORBIKE`) và `name`. `monthlyPass` là `null` hoặc có `passNumber`, `validUntil`. `exitTime` có thể `null`. Hai field tiền là chuỗi số đồng, trả `null` trước khi xe ra. `receiptNumber` có giá trị khi thu tiền. |

### `POST /parking-registrations`

- **Quyền.** `HOMEOWNER` cho căn đang được gán. Nếu chuyển chủ hoàn tất trước khi BE kiểm tra lại quyền trong transaction, chủ cũ nhận `403 APARTMENT_NOT_OWNED`. BE không tạo xe hoặc đơn trong trường hợp này.
- **Request.** Body bắt buộc `apartmentId`, `licensePlate`, `vehicleType` và `requestedStartDate` dạng ngày, từ hôm nay trở đi theo giờ Việt Nam. `brand` tùy chọn tối đa 100 ký tự và `color` tối đa 50 ký tự. Hai field này chấp nhận `null`.
- **Response.** `201` với `data` là `ParkingRegistration` có `status: "PENDING"`.
- **Lỗi.** `400 INVALID_INPUT`, `403 APARTMENT_NOT_OWNED`, `409 REGISTRATION_EXISTS` nếu xe đã có đăng ký chờ hoặc đã duyệt, hoặc `409 VEHICLE_TYPE_MISMATCH` nếu biển số đã gắn với loại xe khác.

### `GET /parking-registrations`

- **Quyền.** `ADMIN` xem tất cả. `HOMEOWNER` chỉ xem đăng ký mình đã nộp và vé tháng của các đơn đó, kể cả sau khi chuyển căn. Bộ lọc `status` áp dụng trong phạm vi này.
- **Request.** Query tùy chọn `status` nhận `PENDING`, `APPROVED`, `REJECTED`, `CANCELLED`, `ENDED`. Không cần body.
- **Response.** `200` với `data` là mảng `ParkingRegistration`, mới nhất trước. Mỗi đơn có `monthlyPasses`, `apartmentId` và `apartmentNumber` của căn dùng khi đăng ký. Quyền gọi API chi tiết căn vẫn theo lần gán chủ hiện hành.
- **Lỗi.** `400 INVALID_INPUT` nếu giá trị `status` sai.

### `POST /parking-registrations/{registrationId}/review`

- **Quyền.** `ADMIN`.
- **Request.** Path `registrationId`. Body bắt buộc `decision` nhận `APPROVED` hoặc `REJECTED`. `note` tối đa 500 ký tự và bắt buộc khi từ chối.
- **Response.** `200` với `data` là `ParkingRegistration` sau khi xét duyệt. Gửi lại cùng quyết định nhận `200` với bản ghi hiện có.
- **Lỗi.** `400 INVALID_INPUT`, `404 REGISTRATION_NOT_FOUND`, `409 REGISTRATION_NOT_PENDING` nếu đăng ký đã ở một trạng thái khác, hoặc `409 CAR_ONLY` khi duyệt đơn xe máy cũ đang chờ.

### `POST /parking-registrations/{registrationId}/monthly-passes`

- **Quyền.** `ADMIN`.
- **Request.** Path `registrationId`. Body bắt buộc `period` dạng `YYYY-MM`. Đăng ký ô tô phải ở trạng thái `APPROVED`. Kỳ sớm nhất là tháng chứa `requestedStartDate` theo lịch Việt Nam.
- **Response.** `201` khi cấp mới hoặc `200` nếu tháng đó đã có vé. `data` là cả `ParkingRegistration`, vé nằm trong `monthlyPasses`. Vé có hiệu lực từ 00:00 ngày đầu kỳ đến trước 00:00 ngày đầu tháng sau theo giờ Việt Nam.
- **Lỗi.** `400 INVALID_INPUT` nếu kỳ thiếu, sai định dạng hoặc quá sớm. Với kỳ quá sớm, `error.fields` chứa `{"field":"period","reason":"BEFORE_REQUESTED_START_MONTH"}`. Các lỗi khác gồm `404 REGISTRATION_NOT_FOUND`, `409 REGISTRATION_NOT_APPROVED` và `409 CAR_ONLY`.

### `GET /parking-areas`

- **Quyền.** `ADMIN`, `GUARD`, `HOMEOWNER`.
- **Request.** Không cần query hoặc body.
- **Response.** `200` với `data` là mảng khu đỗ ô tô sắp theo mã khu. `occupied` tính mọi lượt chưa ra, kể cả xe chưa ghi ô đỗ. `available` lấy `capacity − occupied`, tối thiểu là `0`.

### `GET /parking-areas/{areaId}/spaces`

- **Quyền.** `ADMIN`, `GUARD`.
- **Response.** `200` với `data` là danh sách ô còn trên sơ đồ sắp theo `code`, kể cả ô tạm ngừng `OUT_OF_SERVICE`. Mỗi ô có `vehicleType`, `operationalStatus`, `occupancyStatus` và tọa độ số `mapX`, `mapY`. `OCCUPIED` biểu thị đang có lượt sử dụng ô. `UNRECORDED_OCCUPANCY` biểu thị chưa ghi nhận lượt sử dụng ô.
- **Khu chưa có ô.** `200` với `data: []`. Khu không tồn tại hoặc ID sai trả `404 AREA_NOT_FOUND`.

### `GET /parking-sessions`

- **Quyền.** `ADMIN`, `GUARD`.
- **Request.** Query tùy chọn `open=true` cho lượt chưa ra, `open=false` cho lượt đã ra, `areaId` để lọc theo khu và `licensePlate` để lọc theo biển số. Không cần body. Ví dụ `/parking-sessions?open=true&licensePlate=30A12345`.
- **Response.** `200` với `data` là mảng `ParkingSession`, tối đa 200 lượt có hoạt động mới nhất khớp bộ lọc. Khi `open=true`, trả toàn bộ lượt đang gửi.
- **Lỗi.** `400 INVALID_INPUT` khi giá trị query sai.

### `POST /parking-sessions/check-in`

- **Quyền.** `ADMIN`, `GUARD`.
- **Request.** Body bắt buộc `licensePlate` và `areaId`. Bổ sung `vehicleType: CAR` khi xe chưa có trong hệ thống. `spaceCode` là mã ô đỗ tùy chọn, tối đa 50 ký tự hoặc `null`.
- **Response.** `201` với `data` là `ParkingSession` mới. Backend chọn `MONTHLY` nếu có vé tháng hợp lệ khi ô tô vào. Vé cũ có kỳ trước tháng của `requestedStartDate` vẫn nằm trong lịch sử nhưng bị bỏ qua khi xe vào. Ô tô thiếu vé hợp lệ nhận `TRIP_CAR`. `fee` và `exitTime` là `null` tại thời điểm này.
- **Lỗi.** `400 INVALID_INPUT`, gồm trường hợp thiếu `vehicleType` khi biển số chưa có hồ sơ. `409` với một trong các mã `VEHICLE_ALREADY_INSIDE`, `VEHICLE_TYPE_MISMATCH`, `AREA_FULL`, `WRONG_AREA`, `AREA_CLOSED`, `AREA_NOT_FOUND`, `SPACE_UNAVAILABLE`.

Ví dụ request ghi ô tô vào khi chưa biết ô đỗ.

<!-- example: POST /parking-sessions/check-in request -->
```json
{
  "licensePlate": "29A-123.45",
  "areaId": "3",
  "vehicleType": "CAR"
}
```

### `POST /parking-sessions/{sessionId}/check-out`

- **Quyền.** `ADMIN`, `GUARD`.
- **Request.** Path `sessionId` là ID lượt gửi đã chọn. Không cần body.
- **Response.** `200` với `data` là `ParkingSession` đã kết thúc. Xem `exitTime`, `fee`, `collectedAmount`, `receiptNumber` để hiển thị kết quả. Lượt vào bằng vé tháng được miễn phí khi xe có vé tháng còn hợp lệ lúc ra. Giống lúc vào, vé cấp trước tháng bắt đầu đề nghị bị bỏ qua. Vé lượt hoặc trường hợp hết hiệu lực sẽ thu phí lượt. Gọi lại nhận kết quả đã lưu.
- **Lỗi.** `404 SESSION_NOT_FOUND` khi ID sai định dạng hoặc không có lượt tương ứng.

Ví dụ response cho lượt ô tô thu 30.000 đồng theo dữ liệu mẫu.

<!-- example: POST /parking-sessions/{sessionId}/check-out response 200 -->
```json
{
  "data": {
    "id": "42",
    "licensePlate": "29A12345",
    "vehicleType": "CAR",
    "areaId": "3",
    "areaCode": "B1-CAR",
    "spaceCode": null,
    "ticket": { "code": "TRIP_CAR", "name": "Vé lượt ô tô" },
    "monthlyPass": null,
    "entryTime": "2026-12-08T02:30:00.000Z",
    "exitTime": "2026-12-08T03:45:00.000Z",
    "fee": "30000",
    "collectedAmount": "30000",
    "receiptNumber": "PX-000042"
  }
}
```
