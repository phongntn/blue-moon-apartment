# Hướng dẫn tích hợp API

Base URL mặc định là `http://127.0.0.1:3000/api/v1` khi gọi từ cùng máy chạy backend. Health check dùng `http://127.0.0.1:3000/health`. [Hướng dẫn bật backend](../README.md) · [Đặc tả OpenAPI](../contracts/openapi.yaml)

Khi cần biết một field có bắt buộc không, gửi ở path, query hay body, hoặc response trả kiểu dữ liệu gì, mở [Tra cứu request và response theo endpoint](api-reference.md). Trang này hướng dẫn thứ tự gọi API theo từng luồng.

## Endpoint hiện có

Các path trong bảng tính từ `/api/v1`.

| Method và path | Quyền | Kết quả chính |
| --- | --- | --- |
| `POST /auth/login` | Công khai | `200`, trả `accessToken`, `expiresIn`, `refreshToken`, `refreshTokenExpiresAt` và `user` trong `data`. |
| `POST /auth/refresh` | Công khai, cần `refreshToken` | `200`, trả cặp token mới cùng cấu trúc với login. Refresh token cũ hết hiệu lực. |
| `POST /auth/logout` | Công khai, cần `refreshToken` | `204`, thu hồi phiên. Access token của phiên đó cũng hết hiệu lực. |
| `GET /me` | Tài khoản có Bearer token hợp lệ | `200`, trả hồ sơ hiện tại trong `data`. |
| `GET /apartments` | `ADMIN`, `HOMEOWNER` | `200`, trả danh sách theo phạm vi quyền hiện tại. Chủ nhà chưa có căn nhận `data: []`. |
| `GET /apartments/{id}` | `ADMIN`, `HOMEOWNER` trong phạm vi căn được xem | `200`, trả chi tiết căn. |
| `POST /apartments/{id}/ownership-assignments` | `ADMIN` | `201`, tạo lần gán chủ đầu tiên. |
| `POST /apartments/{id}/ownership-transfers` | `ADMIN` | `201`, kết thúc lần gán đang hiệu lực và tạo lần gán mới. |
| `GET /accounts` | `ADMIN` | `200`, tra cứu theo `role`, `status`, `q` và trả `meta` để phân trang. |
| `POST /accounts` | `ADMIN` | `201`, tạo tài khoản `HOMEOWNER` ở trạng thái `ACTIVE`. |
| `PATCH /accounts/{id}/status` | `ADMIN` | `200`, khóa hoặc mở khóa tài khoản `HOMEOWNER`. Gửi lại trạng thái hiện tại vẫn trả `200`. |
| `GET /operation-map/floors/{floor}` | `ADMIN` | `200`, căn hộ, chủ hiệu lực, thiết bị và cảnh báo cháy chưa xử lý theo tầng. |
| `GET /operation-map/floors/{floor}/layout` | `ADMIN` | `200`, vị trí căn hộ và thiết bị trên mặt bằng tầng 6–25 của FE-Admin. |
| `GET /operation-map/basements` | `ADMIN` | `200`, vị trí ô tô, trạng thái ô và số xe chưa gán ô theo hầm B1–B3. |
| `GET /apartments/{apartmentId}/residencies` | `ADMIN`, `HOMEOWNER` có quyền hiện tại với căn | `200`, trả cư trú hiện tại hoặc lịch sử theo `scope`. |
| `POST /apartments/{apartmentId}/residencies` | `ADMIN` | `201`, ghi nhận vào ở cho cư dân mới hoặc đã có hồ sơ. |
| `PATCH /apartments/{apartmentId}/residents/{residentId}` | `ADMIN`, `HOMEOWNER` có quyền hiện tại với căn | `200`, sửa tên hoặc số điện thoại của người đang cư trú tại căn. |
| `PATCH /apartments/{apartmentId}/residencies/{residencyId}/move-out` | `ADMIN` | `200`, ghi ngày ra ở của lần cư trú đang mở. |
| `GET /fee-types` | `ADMIN`, `HOMEOWNER` | `200`, trả các loại phí, đơn giá đang áp và lịch sử đơn giá. |
| `POST /fee-types/{feeTypeId}/rates` | `ADMIN` | `201`, đóng đơn giá đang mở và mở đơn giá mới từ ngày 1 của một tháng. Gửi lại cùng thay đổi trả `200`. |
| `GET /apartments/{apartmentId}/utility-readings` | `ADMIN`, `HOMEOWNER` có quyền hiện tại với căn | `200`, trả chỉ số điện nước kèm tiền tạm tính, lọc theo `utilityType`, `from`, `to`. |
| `POST /apartments/{apartmentId}/utility-readings` | `ADMIN` | `201`, ghi chỉ số một kỳ. Gửi lại đúng chỉ số đã lưu trả `200` và không tạo bản ghi mới. |
| `PATCH /apartments/{apartmentId}/utility-readings/{readingId}` | `ADMIN` | `200`, sửa chỉ số khi chưa nằm trong hóa đơn đã phát hành. |
| `GET /apartments/{apartmentId}/invoice-preview?period=` | `ADMIN` | `200`, tính trước từng dòng phí và tổng tiền, không ghi dữ liệu. |
| `POST /apartments/{apartmentId}/invoices` | `ADMIN` | `201`, phát hành hóa đơn của kỳ. Phát hành lại cùng kỳ trả `200` với hóa đơn đã có. |
| `GET /invoices` | `ADMIN`, `HOMEOWNER` | `200`, danh sách hóa đơn theo quyền, lọc theo `apartmentId`, `period`, `status`. |
| `GET /invoices/{invoiceId}` | `ADMIN`, `HOMEOWNER` có quyền hiện tại với căn | `200`, chi tiết hóa đơn kèm các dòng phí. |
| `POST /invoices/{invoiceId}/payment-due-reminder` | `ADMIN` | `200`, kết quả gửi nhắc hạn thủ công cho một hóa đơn. |
| `GET /alerts` | `HOMEOWNER` | `200`, nhắc hạn đã phân phối cho chính tài khoản và còn trong quyền xem. |
| `PATCH /alerts/{id}/receipt` | `HOMEOWNER` | `200`, lưu thời điểm đọc lần đầu với body `{"read":true}`. |
| `POST /payments` | `ADMIN`, `HOMEOWNER` với hóa đơn của căn đang sở hữu | `201`, tạo giao dịch chờ xác nhận. Cùng người tạo gửi lại đúng nội dung và còn quyền xem ít nhất một khoản phân bổ nhận `200`. |
| `GET /payments`, `GET /payments/{paymentId}` | `ADMIN`, `HOMEOWNER` | `200`, giao dịch theo quyền. Chủ nhà chỉ thấy khoản thuộc căn đang sở hữu. |
| `POST /payments/{paymentId}/confirm` | `ADMIN` | `200`, xác nhận đã nhận tiền với mã giao dịch hoặc số phiếu thu. Gửi lại cùng mã không đổi kết quả. |
| `POST /payments/{paymentId}/reject` | `ADMIN` | `200`, từ chối và giải phóng khoản giữ. |
| `POST /payments/{paymentId}/cancel` | `ADMIN`, hoặc `HOMEOWNER` đã tạo giao dịch và còn quyền với tất cả căn có phân bổ | `200`, hủy giao dịch đang chờ. |
| `GET /request-categories` | `ADMIN`, `HOMEOWNER` | `200`, danh mục phản ánh đang dùng. |
| `POST /service-requests` | `HOMEOWNER` với căn đang sở hữu | `201`, phản ánh mới `NEW` kèm mã `PA-...`. |
| `GET /service-requests`, `GET /service-requests/{requestId}` | `ADMIN` xem tất cả. `HOMEOWNER` xem phản ánh thuộc căn đang sở hữu. | `200`, danh sách hoặc chi tiết kèm dòng thời gian. |
| `POST /service-requests/{requestId}/status` | `ADMIN`, hoặc `HOMEOWNER` hủy phản ánh `NEW` của căn đang sở hữu | `200`, chi tiết phản ánh sau cập nhật, kèm lịch sử. |
| `POST /service-requests/{requestId}/replies` | `ADMIN` | `201`, thêm câu trả lời khi phản ánh chưa đóng. |
| `GET /announcements`, `GET /announcements/{announcementId}` | `ADMIN`, `HOMEOWNER` | `200`, thông báo theo phạm vi nhận. |
| `POST /announcements`, `PUT /announcements/{announcementId}` | `ADMIN` | Tạo (`201`) hoặc sửa nháp (`200`). |
| `POST /announcements/{announcementId}/publish`, `/archive` | `ADMIN` | `200`, đăng hoặc lưu trữ. Gửi lại không đổi kết quả. |
| `POST /announcements/{announcementId}/read` | `HOMEOWNER` | `200`, đánh dấu đã đọc. |
| `GET /facilities`, `GET /facilities/{facilityId}` | `ADMIN`, `TECHNICIAN`, `HOMEOWNER` | `200`, thông tin thiết bị và trạng thái. Admin và kỹ thuật viên xem được lần đổi gần nhất và lịch sử. |
| `POST /facilities` | `ADMIN` | `201`, thêm thiết bị. |
| `POST /facilities/{facilityId}/status` | `ADMIN`, `TECHNICIAN` | `200`, trạng thái mới kèm dòng lịch sử. |
| `POST /parking-registrations` | `HOMEOWNER` với căn đang sở hữu | `201`, đăng ký gửi xe tháng `PENDING`. |
| `GET /parking-registrations` | `ADMIN` xem tất cả. `HOMEOWNER` xem đơn mình đã nộp | `200`, kèm vé tháng của các đơn trong phạm vi được xem. |
| `POST /parking-registrations/{registrationId}/review` | `ADMIN` | `200`, duyệt hoặc từ chối. |
| `POST /parking-registrations/{registrationId}/monthly-passes` | `ADMIN` | Từ tháng của `requestedStartDate`. Cấp mới trả `201`, cấp lại cùng kỳ trả `200`. |
| `GET /parking-areas` | `ADMIN`, `GUARD`, `HOMEOWNER` | `200`, sức chứa, số xe đang gửi, số chỗ trống. |
| `GET /parking-areas/{areaId}/spaces` | `ADMIN`, `GUARD` | `200`, mã ô, loại xe, trạng thái và tọa độ sơ đồ của khu. |
| `GET /parking-sessions` | `ADMIN`, `GUARD` | `200`, lượt gửi theo `open`, `areaId`, `licensePlate`. |
| `POST /parking-sessions/check-in` | `ADMIN`, `GUARD` | `201`, lượt gửi mới. |
| `POST /parking-sessions/{sessionId}/check-out` | `ADMIN`, `GUARD` | `200`, kết thúc lượt gửi và số tiền thu. |

## Đăng nhập và đọc dữ liệu

- Gửi `username` và `password` dưới dạng JSON khi đăng nhập. Backend bỏ khoảng trắng ở hai đầu và chuyển username thành chữ thường. Dùng `data.accessToken` cho header `Authorization: Bearer <accessToken>` trên các request được bảo vệ.
- Access token có hạn `900` giây. Login còn trả `refreshToken` để gia hạn phiên. Xem [Phiên đăng nhập trên desktop và mobile](#phiên-đăng-nhập-trên-desktop-và-mobile) để xử lý token hết hạn và đăng xuất.
- Các API nghiệp vụ trả dữ liệu thành công trong `data` và trả lỗi trong `error`. ID như `id`, `homeownerAccountId` và `assignmentId` là chuỗi số nguyên dương. `area` là chuỗi thập phân hai chữ số, ví dụ `"72.00"`. Thời điểm trả dạng ISO 8601 UTC.
- Danh sách căn hộ hiện trả toàn bộ các căn người dùng được phép xem. Chi tiết căn cho `ADMIN` có `currentOwnership`, với giá trị `null` nếu chưa có lần gán hiệu lực. Trường này được bỏ khỏi response của `HOMEOWNER`.

## Phiên đăng nhập trên desktop và mobile

Desktop và mobile dùng cùng các quy tắc dưới đây.

| Tình huống | Hành vi đã chốt |
| --- | --- |
| Access token hết hạn sau `900` giây | Ứng dụng tự gia hạn bằng `POST /auth/refresh`, không yêu cầu nhập lại mật khẩu. |
| Thời hạn phiên | Hết hạn sau 7 ngày không gia hạn và không kéo dài quá 30 ngày kể từ lúc đăng nhập. Sau đó người dùng đăng nhập lại. |
| Đăng xuất | Chỉ kết thúc phiên trên thiết bị đang dùng. Các thiết bị khác đăng nhập cùng tài khoản vẫn hoạt động. |
| Đăng nhập trên nhiều thiết bị | Mỗi lần đăng nhập tạo một phiên riêng. Không giới hạn số thiết bị. |
| Tài khoản bị khóa | Mọi phiên trên mọi thiết bị kết thúc ngay. |
| Gửi lại refresh token đã dùng | Backend coi là token bị lộ và kết thúc phiên đó. |

Mỗi lần gia hạn trả cặp token mới. Lưu cả `accessToken` và `refreshToken` mới, vì refresh token cũ không dùng lại được. Lưu `refreshToken` ở nơi an toàn trên thiết bị, ví dụ `flutter_secure_storage`.

### Khi API trả 401

1. Khi một request nhận `401 UNAUTHORIZED`, bắt đầu một lần refresh nếu chưa có lần nào đang chạy. Các request khác nhận `401` trong lúc đó chờ kết quả của lần refresh này, không gửi refresh riêng.
2. Refresh trả `200`: lưu cặp token mới và gửi lại các request đang chờ bằng access token mới. Mỗi request chỉ được gửi lại một lần.
3. Refresh trả `401 INVALID_REFRESH_TOKEN`: phiên đã hết hạn, đã đăng xuất, tài khoản bị khóa hoặc token đã bị thu hồi. Xóa cả hai token, hủy các request đang chờ và đưa người dùng về màn đăng nhập.
4. Nếu request gửi lại sau khi refresh thành công vẫn nhận `401`, xử lý như bước 3.

Backend chỉ chấp nhận một lần refresh cho mỗi refresh token. Hai yêu cầu đồng thời dùng cùng token trả một `200`, một `401 INVALID_REFRESH_TOKEN`. Sau khi cả hai kết thúc, cả access token và refresh token từ phản hồi `200` của phiên đó đều hết hiệu lực.

### Lỗi mạng khác với phiên hết hiệu lực

Chỉ `401` mới cho biết phiên không còn dùng được. Khi request hoặc refresh không nhận được response (mất mạng, timeout) hoặc nhận `5xx`, giữ nguyên token và phiên. Báo lỗi kết nối và cho người dùng thử lại. Nếu refresh lỗi mạng sau khi backend đã đổi token, lần thử lại bằng token cũ trả `401 INVALID_REFRESH_TOKEN` và người dùng đăng nhập lại, xử lý theo bước 3.

### Đăng xuất

Gửi `POST /auth/logout` với refresh token hiện tại, rồi xóa cả hai token và về màn đăng nhập. Xóa token trên thiết bị cả khi request lỗi mạng. API trả `204` kể cả khi phiên đã hết hạn hoặc đã bị thu hồi. Nếu refresh chạy cùng lúc, backend vẫn thu hồi đúng phiên của thiết bị đã đăng xuất. Bỏ qua phản hồi refresh đến sau khi đã đăng xuất.

## Gán và chuyển chủ từ desktop

Lấy `id` của căn từ API danh sách. Với Bearer token của `ADMIN`, gọi `GET /accounts?role=HOMEOWNER&status=ACTIVE&q=lan&page=1&pageSize=20` để tìm người nhận. Hiển thị `displayName` và `username` trong bộ chọn. Khi Admin chọn một người, dùng `data[].id` của người đó làm `homeownerAccountId`. Với tài khoản vừa tạo, có thể lấy ID trực tiếp từ `data.id` của `POST /accounts`. Các ID dưới đây chỉ minh họa định dạng.

Đổi từ khóa thì quay về trang 1. Còn trang tiếp theo khi `meta.page * meta.pageSize < meta.total`. Xem các trường, mã lỗi và ví dụ response trong [API reference](api-reference.md#get-accounts).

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

## Tạo, khóa và mở khóa tài khoản chủ nhà

`POST /accounts` nhận `username`, `displayName`, `email`, `password` và `phoneNumber` nếu có. Backend chuẩn hóa `username` và `email` thành chữ thường sau khi bỏ khoảng trắng ở hai đầu. Mật khẩu cần ít nhất 12 ký tự và tối đa 72 byte UTF-8. Response có `data` gồm `id`, `username`, `displayName`, `role` và `status`.

Gửi `{"status":"LOCKED"}` đến `PATCH /accounts/{id}/status` với ID tài khoản chủ nhà. Sau khi khóa, lần đăng nhập tiếp theo trả `401 INVALID_CREDENTIALS` và mọi phiên của tài khoản bị thu hồi. Gửi `{"status":"ACTIVE"}` đến cùng endpoint để mở khóa. Chủ nhà cần đăng nhập lại để nhận phiên mới.

## Ghi nhận và cập nhật cư trú

- Để xem cư trú hiện tại, dùng `GET /apartments/{apartmentId}/residencies` hoặc `?scope=current`. Dùng `?scope=all` để xem cả lịch sử. Chủ nhà chỉ được đọc căn hiện có quyền. Với chủ nhà, các dòng ngoài thời gian cư trú hiện tại vẫn có mốc ngày và loại cư trú nhưng trả `resident: null`. `ADMIN` nhận hồ sơ cư dân cả trong lịch sử.
- Khi vào ở, `POST /apartments/{apartmentId}/residencies` nhận `moveInDate`, `residencyType` và đúng một trong hai trường `residentId` hoặc `resident`. Dùng `residentId` cho người đã có hồ sơ. Với người mới, gửi `resident` gồm `fullName` và `phoneNumber` nếu có.
- Khi sửa hồ sơ người đang cư trú, gửi `fullName` hoặc `phoneNumber` vào `PATCH /apartments/{apartmentId}/residents/{residentId}`. Có thể gửi cả hai trường. Gửi `{"phoneNumber":null}` để xóa số điện thoại.
- Khi ra ở, gửi `moveOutDate` đến `PATCH /apartments/{apartmentId}/residencies/{residencyId}/move-out`. Ngày ra phải sau ngày vào. Ngày vào và ra có dạng `YYYY-MM-DD` và không sau ngày hiện tại theo `Asia/Ho_Chi_Minh`.

Trong dữ liệu cư trú, `id` là ID lần cư trú, còn `resident.id` là ID hồ sơ người khi có hồ sơ trong response. Với các dòng cư trú hiện tại, cả hai vai trò đều nhận `resident` gồm `id`, `fullName` và `phoneNumber`.

## Nhập chỉ số điện nước và biểu phí

- Mỗi lần ghi gửi `utilityType` (`ELECTRICITY` hoặc `WATER`), `period` dạng `YYYY-MM`, `currentReading` và `note` nếu có. Đơn vị theo loại dịch vụ: điện `kWh`, nước `m3`. Người ghi là tài khoản đang đăng nhập, client không gửi trường này.
- Bỏ `previousReading` để backend lấy chỉ số mới của kỳ gần nhất trước đó. Lần ghi đầu tiên của căn và loại dịch vụ phải gửi `previousReading`. Khi thay đồng hồ, gửi `previousReading` mới kèm `note`.
- Kỳ không được sau kỳ hiện tại theo `Asia/Ho_Chi_Minh`. Không ghi được kỳ cũ hơn kỳ đã có chỉ số, vì chỉ số cũ của các kỳ sau đã nối theo.
- Chỉ số gửi dạng chuỗi như `"1610.5"` hoặc số, tối đa 3 chữ số thập phân. Response trả chỉ số và lượng tiêu thụ dạng chuỗi 3 chữ số thập phân. Gửi chuỗi để tránh sai số của số thực.
- Gửi lại đúng chỉ số của một kỳ đã lưu trả `200` với bản ghi hiện có. Gửi số khác trả `409 READING_ALREADY_EXISTS`; dùng `PATCH` để sửa.
- Sửa được khi chỉ số chưa nằm trong hóa đơn `ISSUED`. Response có `locked: true` khi không sửa được nữa. Khi đổi `currentReading`, chỉ số cũ của kỳ kế tiếp tự đổi theo.
- `charge` là tiền tạm tính để đối chiếu: `amount` là số đồng, bằng lượng tiêu thụ nhân đơn giá của kỳ, làm tròn nửa lên. `charge` là `null` khi kỳ chưa có đơn giá. Xem [bộ dữ liệu tính tay](billing-dataset.md).
- Đơn giá mới bắt đầu từ ngày 1 của tháng và áp cho kỳ đó trở đi. Không đổi giá cho kỳ đã có hóa đơn `ISSUED` dùng loại phí đó.

## Lập và xem hóa đơn

- Mỗi căn có một hóa đơn thường kỳ cho mỗi tháng, số hóa đơn là `HD-YYYYMM-<mã căn>`, ví dụ `HD-202607-A102`. Số này dùng để nhận diện hóa đơn trùng.
- Hóa đơn gồm phí quản lý (diện tích × đơn giá m²), tiền điện và nước (lượng tiêu thụ × đơn giá) và một dòng `PARKING_MONTHLY` cho mỗi vé đủ điều kiện. Đơn giá lấy theo ngày 1 của kỳ. Tổng cộng các dòng đã làm tròn đến đồng.
- Desktop gọi `GET .../invoice-preview?period=` để hiển thị từng dòng, số lượng, đơn giá và tổng. Xem `missing` để xác định chỉ số hoặc đơn giá cần bổ sung. Khi `issuedInvoiceId` có giá trị, API trả các dòng đã lưu của hóa đơn đó.
- `POST .../invoices` tính lại ngay lúc phát hành rồi lưu số lượng, đơn vị, đơn giá và thành tiền của từng dòng. Đổi biểu phí về sau không làm đổi hóa đơn này. Chỉ số điện nước đã vào hóa đơn bị khóa sửa.
- Nhấn phát hành hai lần, hoặc hai Admin phát hành cùng lúc, đều chỉ tạo một hóa đơn; request sau nhận `200` với hóa đơn đã có. Gửi `dueDate` khác hóa đơn đã có trả `409 INVOICE_ALREADY_ISSUED`.
- Chủ nhà thấy hóa đơn của các căn đang sở hữu, kể cả các kỳ trước khi nhận căn. Chủ cũ không còn xem được sau khi chuyển chủ. Hóa đơn ngoài quyền trả `404 INVOICE_NOT_FOUND`.
- `paidAmount`, `outstandingAmount` và `paymentStatus` tính từ các khoản thanh toán thành công. Khi chưa có thanh toán, số còn nợ bằng tổng tiền.

## Thanh toán và công nợ

- Không dùng cổng thanh toán. Chủ nhà chuyển khoản hoặc nộp tiền mặt, rồi Admin xác nhận thủ công trên desktop. Chỉ `ADMIN` được xác nhận hoặc từ chối.
- Bằng chứng là `providerReference`: mã giao dịch ngân hàng với `BANK_TRANSFER`, số phiếu thu với `CASH`. Mỗi mã chỉ xác nhận được một giao dịch. Backend lưu người xác nhận và thời điểm.
- Admin xác nhận `PENDING` thành `SUCCEEDED` hoặc từ chối thành `FAILED`. Admin hoặc chủ nhà đã tạo và vẫn sở hữu mọi căn có phân bổ mới được hủy cả giao dịch. Hủy khi thiếu quyền trả `404 PAYMENT_NOT_FOUND`. Giao dịch `PENDING` hết hạn sau 24 giờ chưa xác nhận.
- Khi tạo giao dịch, gửi `reference` là mã client tự sinh (ví dụ UUID) cho mỗi lần bấm trả, và `allocations` gồm từng hóa đơn với số tiền trả. Số tiền là đồng nguyên dương và không vượt `payableAmount` của hóa đơn.
- Cùng người tạo gửi lại đúng `reference` và nội dung nhận `200` với cùng `id` và phạm vi hiện tại. Nếu đã mất quyền với mọi khoản phân bổ, API trả `404 PAYMENT_NOT_FOUND`. Một `reference` thuộc giao dịch khác trả `409 PAYMENT_REFERENCE_USED`.
- Trên hóa đơn, `outstandingAmount` là công nợ và chỉ giảm khi giao dịch `SUCCEEDED`. `pendingAmount` là phần đang được giữ bởi giao dịch chờ. `payableAmount = outstandingAmount − pendingAmount` là số còn đưa được vào giao dịch mới. Khi giao dịch thất bại, bị hủy hoặc hết hạn, khoản giữ được giải phóng.
- Hai yêu cầu tạo giống nhau chạy đồng thời chỉ tạo một giao dịch. Hai giao dịch khác nhau trên cùng hóa đơn được xử lý lần lượt để tổng giữ không vượt số còn nợ. Chủ nhà xem lịch sử và tổng tiền của những khoản thuộc căn đang sở hữu. `initiatedBy` và `resolvedBy` trả `null` cho chủ nhà. `providerReference` và `failureReason` cũng trả `null` khi giao dịch có phần ngoài quyền xem.

## Phản ánh và thông báo

- Chủ nhà gửi phản ánh cho căn đang sở hữu, chọn danh mục từ `GET /request-categories`. Chưa hỗ trợ đính kèm ảnh.
- Admin xem mọi phản ánh. Chủ nhà xem phản ánh và lịch sử của các căn đang sở hữu. Chi tiết hoặc thao tác trên phản ánh ngoài phạm vi trả `404 REQUEST_NOT_FOUND`. Lịch sử giữ ID và tên hiển thị của người gửi cũng như các mốc xử lý.
- Đường đi trạng thái:

  | Từ | Sang | Ai |
  | --- | --- | --- |
  | `NEW` | `IN_PROGRESS`, `REJECTED` | Admin |
  | `IN_PROGRESS` | `RESOLVED`, `REJECTED` | Admin |
  | `NEW` | `CANCELLED` | Chủ nhà hiện tại của căn |

  `RESOLVED`, `REJECTED`, `CANCELLED` là kết thúc. Chuyển sang `RESOLVED` hoặc `REJECTED` phải có `note` để chủ nhà biết kết quả.
- Mỗi lần đổi trạng thái gửi `expectedStatus` là trạng thái đang hiển thị. Nếu người khác đã đổi trước, API trả `409 STATUS_CHANGED`; tải lại phản ánh rồi quyết định tiếp. Gửi lại đúng thay đổi vừa làm sau timeout trả `200` và không ghi thêm lịch sử.
- Admin trả lời mà không đổi trạng thái bằng `POST .../replies`. Mọi thao tác nằm trong `history` với người làm, thời điểm, nội dung và trạng thái trước, sau. Mobile hiển thị tiến độ từ `history` và dùng `lastUpdatedAt` để biết có cập nhật mới. Backend chưa gửi push notification.
- Thông báo có `audience`: `ALL` cho cả tòa, `APARTMENTS` cho các căn trong `apartmentIds`. Chủ nhà chỉ thấy thông báo `PUBLISHED`, chưa quá `expiresAt` và gửi cả tòa hoặc gửi căn đang sở hữu. Trả lời riêng cho từng căn đi qua phản ánh, không qua thông báo.
- Thông báo tạo ở dạng nháp, trừ khi gửi `publish: true`. Chỉ nháp mới sửa được; sửa thì gửi lại toàn bộ nội dung. `readAt` là lần đầu chủ nhà mở, để mobile hiện chưa đọc.

## Tình trạng thiết bị

- Vai trò mới `TECHNICIAN` (kỹ thuật viên), tài khoản mẫu `kythuat`. Kỹ thuật viên chỉ dùng được API thiết bị; các API khác trả `403`.
- Trạng thái: `OPERATIONAL` (hoạt động), `MAINTENANCE` (đang bảo trì), `BROKEN` (hỏng), `OUT_OF_SERVICE` (ngừng sử dụng). Chuyển giữa các trạng thái nào cũng được, nhưng sang `BROKEN` hoặc `OUT_OF_SERVICE` phải có `note`.
- Admin và kỹ thuật viên thấy ai đổi, lúc nào, ghi chú gì (`lastChange`, `history`). Chủ nhà thấy thông tin thiết bị và trạng thái, với hai trường lịch sử trả `null` khi có trong response.
- Mỗi lần cập nhật gửi `expectedStatus` là trạng thái đang hiển thị. Hai người cùng cập nhật từ một trạng thái cũ thì người sau nhận `409 STATUS_CHANGED` và phải tải lại. Gửi lại đúng thay đổi vừa làm trả `200`.
- Trạng thái hiện tại chỉ đổi qua một dòng lịch sử; database từ chối dòng lịch sử không bắt đầu từ trạng thái hiện tại.

## Gửi xe

- Vai trò mới `GUARD` (bảo vệ), tài khoản mẫu `baove`. Bảo vệ chỉ dùng API xe vào, xe ra, lượt gửi và khu đỗ.
- Biển số được chuẩn hóa: viết hoa, bỏ khoảng trắng, dấu chấm, dấu gạch. `30a-123.45` và `30A12345` là cùng một xe.
- Sau khi chuyển căn, người nộp vẫn xem được đơn và vé tháng của mình. Chủ mới xem các đơn do chính mình nộp. Phần chọn căn khi tạo đơn dùng danh sách căn đang được gán. Khi gặp `403 APARTMENT_NOT_OWNED`, tải lại danh sách căn.
- Admin chỉ cấp vé cho đơn ô tô đã duyệt. Khi từ chối đơn, Admin phải nhập lý do. Nếu `requestedStartDate` là ngày 15/01 thì kỳ sớm nhất là tháng 1 cùng năm. Chọn tháng 12 năm trước trả `400 INVALID_INPUT` với lý do `BEFORE_REQUESTED_START_MONTH` ở `period`. Vé có hiệu lực theo tháng Việt Nam. Số dư hóa đơn được theo dõi riêng với hiệu lực vé.
- Admin và bảo vệ có thể đọc từng khu qua `GET /parking-areas/{areaId}/spaces`. `UNRECORDED_OCCUPANCY` nghĩa là chưa ghi nhận xe ở ô. Lấy sức chứa còn lại từ `GET /parking-areas`. FE-Admin dùng `GET /operation-map/basements` cho sơ đồ hầm B1–B3.
- `capacity` là sức chứa danh nghĩa. `available` trừ ô đang ngừng hoạt động còn trên sơ đồ và tất cả lượt xe chưa ra. Khu đóng hoặc bảo trì báo còn 0 chỗ. Check-in áp dụng cùng giới hạn này.
- Khi ô tô vào bãi, bảo vệ chọn khu (`areaId`), nhập biển số và ô đỗ nếu biết. Ô tô có vé tháng hợp lệ nhận `MONTHLY`, các lượt ô tô còn lại nhận `TRIP_CAR`. Xe lần đầu vào phải gửi `vehicleType: CAR`. Xe chưa ra thì không vào lại được (`VEHICLE_ALREADY_INSIDE`). Khu đầy trả `AREA_FULL`. Số xe trong khu tính cả xe không ghi ô đỗ.
- Khi xe ra, gọi theo `sessionId` (tìm bằng `GET /parking-sessions?open=true&licensePlate=...`). Vé tháng còn hiệu lực lúc ra được miễn phí. Lượt ô tô hoặc vé tháng hết hiệu lực trong lúc gửi thu 30.000 đồng tiền mặt theo dữ liệu mẫu, có số phiếu `PX-...`. Lượt xe máy cũ vẫn có thể kết thúc theo biểu phí đã cấu hình. Gọi lại cho lượt đã ra trả cùng kết quả, không thu lần hai.
- Hai xe tranh chỗ cuối cùng được xử lý lần lượt: một xe vào, xe kia nhận `AREA_FULL`.

**Khi bàn giao căn hộ.** Quyền tạo đơn theo lần gán chủ đang hiệu lực. BE giữ người nộp gốc, đơn, vé và lượt xe đang mở. Admin vẫn có thể duyệt đơn cũ và cấp vé sau khi duyệt. Cần đối chiếu xe còn gửi tại căn trước khi làm hai bước này. Đơn `PENDING` hoặc `APPROVED` vẫn giữ biển số (`409 REGISTRATION_EXISTS`). Nếu Admin từ chối đơn chờ kèm lý do, chủ mới có thể đăng ký lại. Chưa có API kết thúc đơn đã duyệt.

**Nhóm cần chốt** điều kiện giữ hoặc kết thúc đơn và vé khi bàn giao, cách tính phí khi bắt đầu giữa tháng và việc áp dụng vé hết hạn trong lúc gửi. Quy tắc lúc xe ra ở trên mô tả hành vi hiện tại.

### Đánh dấu trường lỗi

Khi lỗi gắn với dữ liệu nhập, `error.fields` liệt kê từng trường và lý do. Với lỗi `400`, backend trả mọi trường sai của cùng một lần gửi.

```json
{
  "error": {
    "code": "INVALID_INPUT",
    "message": "Utility reading details are invalid.",
    "fields": [{ "field": "currentReading", "reason": "BELOW_PREVIOUS_READING" }]
  }
}
```

| `reason` | Ý nghĩa |
| --- | --- |
| `REQUIRED`, `INVALID_FORMAT`, `INVALID_VALUE`, `UNKNOWN_FIELD` | Thiếu trường, sai định dạng, giá trị không thuộc danh sách hoặc trường không được hỗ trợ. |
| `FUTURE_PERIOD` | Kỳ sau kỳ hiện tại. |
| `REQUIRED_FOR_FIRST_READING` | Lần ghi đầu cần `previousReading`. |
| `REQUIRED_WHEN_PREVIOUS_DIFFERS` | `previousReading` khác chỉ số mới của kỳ trước nên cần `note`. |
| `BELOW_PREVIOUS_READING` | Chỉ số mới thấp hơn chỉ số cũ. |
| `ALREADY_RECORDED`, `LATER_PERIOD_RECORDED` | Kỳ đã có chỉ số khác, hoặc đã có chỉ số của kỳ sau. |
| `NEXT_PERIOD_LOCKED`, `ABOVE_NEXT_READING` | Đổi chỉ số mới sẽ làm sai kỳ kế tiếp đã phát hành hoặc vượt chỉ số kỳ kế tiếp. |
| `NOT_FIRST_DAY_OF_MONTH`, `NOT_AFTER_CURRENT_RATE`, `PERIOD_ALREADY_INVOICED` | Ngày bắt đầu đơn giá không phải ngày 1, không sau đơn giá đang mở, hoặc kỳ đã có hóa đơn phát hành. |

## Xử lý lỗi ở frontend

Đọc `error.code` để chọn cách xử lý. `error.message` là thông báo đi kèm.

| HTTP và mã lỗi | Cách xử lý |
| --- | --- |
| `400 INVALID_INPUT`, `INVALID_APARTMENT_ID` hoặc `INVALID_JSON` | Kiểm tra dữ liệu đã nhập, ID và JSON gửi đi. |
| `401 INVALID_CREDENTIALS` khi đăng nhập | Hiển thị lỗi đăng nhập. Tài khoản bị khóa và sai thông tin đăng nhập dùng cùng mã. |
| `401 UNAUTHORIZED` ở API được bảo vệ | Gia hạn phiên theo [quy trình khi API trả 401](#khi-api-trả-401). |
| `401 INVALID_REFRESH_TOKEN` | Xóa token đã lưu và đưa về màn đăng nhập. |
| Không có response hoặc `5xx` | Giữ phiên, báo lỗi kết nối và cho thử lại. Không đưa về màn đăng nhập. |
| `400 INVALID_INPUT` có `fields` | Đánh dấu các ô theo `fields[].field` và hiển thị lý do theo `fields[].reason`. |
| `409 READING_ALREADY_EXISTS` | Tải lại chỉ số của kỳ và mở màn sửa. |
| `409 READING_LOCKED` | Chỉ số đã vào hóa đơn phát hành, chỉ cho xem. |
| `403 FORBIDDEN` | Báo tài khoản thiếu quyền thực hiện thao tác. |
| `404 APARTMENT_NOT_FOUND` | Kiểm tra lại danh sách căn. Với chủ nhà, một căn ngoài phạm vi quyền cũng trả `404`. |
| `409 APARTMENT_ALREADY_ASSIGNED` | Cập nhật chi tiết căn. Căn đã có lịch sử gán chủ; luồng chuyển chủ cần một lần gán đang hiệu lực. |
| `409 OWNERSHIP_CHANGED` | Tải chi tiết mới và yêu cầu người dùng xác nhận lại. Gửi `expectedAssignmentId` mới nếu tiếp tục. |
| `409 SAME_HOMEOWNER` hoặc `OWNERSHIP_PERIOD_CONFLICT` | Yêu cầu chọn tài khoản khác nếu trùng chủ; tải lại chi tiết và báo ban quản lý nếu xung đột khoảng hiệu lực vẫn còn. |
| `404 ACCOUNT_NOT_FOUND`, `RESIDENT_NOT_FOUND` hoặc `RESIDENCY_NOT_FOUND` | Kiểm tra ID và tải lại dữ liệu. Hồ sơ chỉ sửa được khi người đó đang ở đúng căn. |
| `409 ACCOUNT_ALREADY_EXISTS` hoặc `ACCOUNT_STATUS_CONFLICT` | Kiểm tra username/email đã dùng hoặc trạng thái tài khoản trước khi khóa. |
| `409 RESIDENCY_PERIOD_CONFLICT` hoặc `RESIDENCY_ALREADY_ENDED` | Tải lại lịch sử. Kiểm tra khoảng ngày bị chồng hoặc lần cư trú đã có ngày ra. |
| `413 PAYLOAD_TOO_LARGE` | Giới hạn body JSON là 64 KiB với thông báo, 16 KiB với thanh toán và phản ánh, 8 KiB với các nhóm còn lại có JSON body. |
| `422 INVALID_HOMEOWNER` | Kiểm tra ID và chọn tài khoản chủ nhà đang hoạt động. |
| `500 INTERNAL_ERROR` | Báo lỗi hệ thống. Nếu một lệnh ghi gặp lỗi hoặc timeout, tải lại trạng thái trước khi thử lại. |
