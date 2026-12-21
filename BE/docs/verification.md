# Kiểm tra backend

Dùng trang này để kiểm tra backend thủ công trước khi bàn giao. Chạy [bộ hồi quy tự động](../README.md#chạy-hồi-quy-trên-postgresql-riêng) cho xác thực, gán/chuyển chủ, hóa đơn, thanh toán, phản ánh và gửi xe. Các ca thủ công bên dưới dùng stack thử riêng từ dữ liệu mẫu. Dùng fixture ban đầu riêng cho các nhóm gán/chuyển chủ (1–7), phiên (8–14), hóa đơn (15–23), thanh toán (24–27), phản ánh (28–30) và các nghiệp vụ sau đó.

## Hồi quy gửi xe

Với `TEST_DATABASE_URL` trỏ đến DB thử đã khởi tạo, chạy `node --test test/parking.test.mjs test/transfer-access.test.mjs` từ `BE/`. Các ca dùng căn, tài khoản chủ nhà và biển số riêng, tính ngày theo lịch Việt Nam tại lúc chạy.

| Ca | Tình huống | Kết quả mong đợi |
| --- | --- | --- |
| P1 | A giữ một căn, chuyển căn có vé tháng cho B khi xe đang gửi. Dùng lại token, thử cả bộ lọc `status`. | A vẫn xem được đơn mình đã nộp và vé đi kèm. B chỉ thấy các đơn mình nộp. Admin thấy toàn bộ đơn. DB giữ người nộp gốc. Bảo vệ vẫn cho xe ra được. |
| P2 | Chuyển chủ khi đơn đang chờ, B gửi lại cùng biển trước và sau khi Admin từ chối đơn cũ. | B không thấy đơn cũ và nhận `409 REGISTRATION_EXISTS` trước khi đơn bị từ chối. Sau đó B tạo và xem được đơn của mình. Đơn chờ chưa thể cấp vé. |
| P3 | Giữ khóa căn, cho chuyển chủ xếp trước hai yêu cầu đăng ký của A và B rồi nhả khóa. | A nhận `403 APARTMENT_NOT_OWNED` và không tạo xe. B nhận `201`. Căn chỉ có đơn của B. |
| P4 | Đăng ký bắt đầu tháng sau, xin cấp vé tháng này. Thử xe vào cả khi có vé cũ cấp sai kỳ. | `400 INVALID_INPUT`, trường `period` có lý do `BEFORE_REQUESTED_START_MONTH`. Không tạo thêm vé. Xe vào bằng vé lượt, vé cũ vẫn được lưu. |
| P5 | Đăng ký từ 15/01 năm sau. Thử tháng 12 năm trước, hai yêu cầu tháng 1 đồng thời, cấp lại rồi cấp tháng 2. | Tháng 12 bị từ chối. Tháng 1 có một vé, nhận `201` và `200`, lặp lại `200`. Kiểm tra trực tiếp trong PostgreSQL hai mốc nửa đêm Việt Nam. Tháng 2 nối tiếp tháng 1. |
| P6 | Mô phỏng vé cũ có hai mốc lệch 7 giờ rồi gọi lại cùng kỳ hợp lệ. | BE nhận diện số vé và trả `200` với cùng ID. Không cấp trùng hoặc tự sửa mốc cũ. |
| P7 | Mô phỏng vé tháng hiện tại có mốc bắt đầu lưu sớm 7 giờ. Cho xe vào sau khi kỳ Việt Nam đã bắt đầu và vé còn trong khoảng hiệu lực đã lưu. | Xe vào bằng vé `MONTHLY` với đúng số vé. |

## Chuẩn bị môi trường thử

Chạy từ `BE/`. Ví dụ dùng project Compose `blue-moon-verify` với cổng API `13000` và cổng database `55434`. Chọn tên project mới hoặc bắt đầu với volume thử trống để có đúng dữ liệu ban đầu.

**Windows PowerShell**

```powershell
$env:BLUE_MOON_API_PORT = '13000'
$env:BLUE_MOON_DB_PORT = '55434'
docker compose -p blue-moon-verify -f database/local-db/compose.yaml --profile app up --build -d --wait
Invoke-RestMethod http://127.0.0.1:13000/health
```

**Bash trên Linux/macOS hoặc WSL**

```bash
BLUE_MOON_API_PORT=13000 BLUE_MOON_DB_PORT=55434 \
  docker compose -p blue-moon-verify -f database/local-db/compose.yaml --profile app up --build -d --wait

curl -fsS http://127.0.0.1:13000/health
```

Health check cần trả `{"status":"ok","database":"connected"}`. Đặt biến `baseUrl` trong Postman thành `http://127.0.0.1:13000/api/v1` và lấy mật khẩu từ [tài liệu seed](../database/local-db/README.md#dữ-liệu-mẫu). Lưu riêng token của `admin`, `hung` và `lan` để kiểm tra quyền trước và sau khi ghi dữ liệu.

## Ca kiểm tra theo thứ tự

| Ca | Kiểm tra | Kết quả mong đợi |
| --- | --- | --- |
| 1 | Login `admin`, `hung`, `lan`. Gọi `/me` bằng token Hùng. | `200`. Hồ sơ và role của `/me` khớp dữ liệu đăng nhập. |
| 2 | Login với mật khẩu sai hoặc tài khoản `locked`; gọi `/me` với **No Auth**. | Login trả `401 INVALID_CREDENTIALS`; `/me` trả `401 UNAUTHORIZED`. |
| 3 | Dùng ba token gọi `GET /apartments`. | Admin thấy 360 căn, Hùng thấy A0601, Lan thấy A0602. Lưu `data[].id` của A0601 và A0603 từ response của admin. |
| 4 | Lấy chi tiết A0601 bằng admin và Hùng. Dùng token Hùng để đọc A0603. | Admin thấy `currentOwnership` của A0601. Hùng xem được A0601 với response bỏ trường này; đọc A0603 trả `404`. Lưu `currentOwnership.assignmentId` của A0601. |
| 5 | Gán A0603 cho Lan bằng admin. Gửi lại cùng request; thử gửi bằng token Hùng. | Lần đầu `201`, lặp lại `409 APARTMENT_ALREADY_ASSIGNED`, token Hùng `403 FORBIDDEN`. |
| 6 | Dùng admin chuyển A0601 từ Hùng sang Lan với `expectedAssignmentId` đã lưu. Gửi lại request dùng ID cũ. | Chuyển chủ trả `201`; `previousAssignmentId` khớp ID cũ. Gửi lại trả `409 OWNERSHIP_CHANGED`. |
| 7 | Dùng lại token từ ca 1 để xem danh sách và chi tiết A0601. | Hùng thấy danh sách rỗng và đọc A0601 trả `404`. Lan thấy A0601, A0602, A0603 và đọc A0601 trả `200`. Admin thấy Lan trong `currentOwnership` của A0601. |
| 8 | Login `admin`. Gọi `POST /auth/refresh` với `refreshToken` vừa nhận. | `200`, trả `accessToken` và `refreshToken` mới khác token cũ. `/me` bằng access token mới trả `200`. |
| 9 | Refresh lại bằng refresh token cũ của ca 8, sau đó refresh bằng token mới. | Cả hai trả `401 INVALID_REFRESH_TOKEN`, vì dùng lại token cũ đã kết thúc phiên. |
| 10 | Login lại, gọi `POST /auth/logout` với refresh token, rồi gọi `/me` bằng access token của phiên đó. | Logout `204`, `/me` trả `401 UNAUTHORIZED`. Logout lần nữa vẫn `204`. |
| 11 | Login `hung`. Admin khóa tài khoản Hùng. Dùng token Hùng gọi `/me` và refresh. | `/me` trả `401 UNAUTHORIZED`, refresh trả `401 INVALID_REFRESH_TOKEN`. Chạy ca này sau cùng vì Hùng bị khóa. |
| 12 | Refresh với body `{}` hoặc `{"refreshToken":"abc"}`. | `400 INVALID_INPUT`. |
| 13 | Login `admin` hai lần để có phiên A và B (hai thiết bị). Logout phiên A, rồi gọi `/me` bằng access token của A và B, sau đó refresh phiên B. | `/me` của A trả `401 UNAUTHORIZED`; `/me` của B trả `200`; refresh B trả `200`. |
| 14 | Login `admin`, gửi đồng thời hai `POST /auth/refresh` với cùng refresh token. Đợi cả hai hoàn tất rồi gọi `/me` và refresh bằng cặp token vừa nhận. | Một request trả `200`, request còn lại trả `401 INVALID_REFRESH_TOKEN`. Cặp token vừa nhận lần lượt trả `401 UNAUTHORIZED` và `401 INVALID_REFRESH_TOKEN`. |
| 15 | Nhập 8 dòng của [bộ dữ liệu tính tay](billing-dataset.md) cho A0602 bằng admin. | Mỗi dòng `201`; `consumption`, `charge.unitPrice` và `charge.amount` khớp bảng. |
| 16 | Gửi lại dòng 8 với cùng chỉ số, rồi với `currentReading` khác. | Lần đầu `200` và danh sách vẫn 8 dòng; lần sau `409 READING_ALREADY_EXISTS` với `fields` trỏ vào `period`. |
| 17 | Gửi body `{}`; gửi `currentReading` thấp hơn chỉ số kỳ trước; ghi lần đầu cho A0603 mà thiếu `previousReading`. | `400 INVALID_INPUT`; `fields` lần lượt có `REQUIRED` cho ba trường, `BELOW_PREVIOUS_READING`, `REQUIRED_FOR_FIRST_READING`. |
| 18 | Dùng token Lan ghi chỉ số A0602; dùng token Hùng đọc chỉ số A0602. | `403 FORBIDDEN`; `404 APARTMENT_NOT_FOUND`. |
| 19 | Admin thêm đơn giá điện `{"unitPrice":"4000","effectiveFrom":"2027-01-01"}`, gửi lại lần nữa, rồi xem `GET /fee-types`. | `201` rồi `200`; đơn giá 3.800 có `effectiveUntil` là `2027-01-01`, `currentRate` vẫn 3.800. |
| 20 | Sau ca 15, gọi `GET /apartments/{A0602}/invoice-preview?period=2026-07` bằng admin. | `issuable: true`; ba dòng phí quản lý 489300, tiền điện 684000, tiền nước 0; tổng 1173300. |
| 21 | Phát hành kỳ đó, gửi lại cùng request, rồi gửi ba request phát hành kỳ 2026-08 cùng lúc. | `201` rồi `200` cùng `id`; ba request đồng thời chỉ tạo một hóa đơn `HD-202608-A0602`. |
| 22 | Sửa chỉ số điện 2026-07 của A0602; thêm đơn giá điện mới; đọc lại hóa đơn 2026-07. | `409 READING_LOCKED`; tổng hóa đơn vẫn 1173300. |
| 23 | Hùng và Lan gọi `GET /invoices`; Hùng đọc chi tiết hóa đơn của A0602. Sau đó chuyển A0602 cho Hùng và đọc lại bằng cả hai. | Trước chuyển: Lan thấy, Hùng nhận `404`. Sau chuyển: Hùng đọc được hóa đơn cũ, Lan nhận `404`. |
| 24 | Tạo hai hóa đơn ISSUED: A (căn của Hùng) nợ 1.000.000, B nợ 600.000. Hùng tạo giao dịch `BANK_TRANSFER` trả A 1.000.000 và B 200.000. | `201 PENDING`. A và B vẫn còn nợ 1.000.000 và 600.000; `payableAmount` là 0 và 400.000. |
| 25 | Gửi lại cùng request; gửi hai giao dịch 300.000 vào B cùng lúc. | Request lặp trả `200` cùng `id`. Hai giao dịch đồng thời: một `201`, một `409 ALLOCATION_REJECTED`. |
| 26 | Admin xác nhận với `{"providerReference":"VCB-0001"}`, rồi gửi lại cùng request. | Hai lần đều `200 SUCCEEDED`. A còn nợ 0 (`PAID`), B còn 400.000 (`PARTIALLY_PAID`). |
| 27 | Tạo giao dịch khác cho B và xác nhận bằng `VCB-0001`; sau đó từ chối giao dịch đó. | `409 PROVIDER_REFERENCE_USED`; từ chối trả `200 FAILED` và `payableAmount` của B trở lại 400.000. |
| 28 | Trước khi chuyển chủ, Hùng gửi `POST /service-requests` cho A0601 với danh mục MAINTENANCE; gửi cho A0603. | `201 NEW`, mã `PA-...`; A0603 trả `403 APARTMENT_NOT_OWNED`. Lan mở phản ánh A0601 nhận `404` trong khi A0601 vẫn thuộc Hùng. |
| 29 | Hai Admin cùng gửi đổi trạng thái với `expectedStatus: "NEW"`, một sang `IN_PROGRESS`, một sang `REJECTED`. | Một `200`, một `409 STATUS_CHANGED`. |
| 30 | Admin trả lời, rồi chuyển `RESOLVED` không có `note`, sau đó có `note`. | Trả lời `201`; thiếu `note` trả `400`; có `note` trả `200` và `closedAt` có giá trị. Hùng thấy đủ 4 dòng lịch sử. |
| 31 | Admin đăng thông báo `ALL`, thông báo `APARTMENTS` cho A0603 và nháp cho A0601. | Hùng chỉ thấy thông báo cả tòa. Sau khi đăng nháp A0601, Hùng thấy thêm thông báo này; Lan vẫn chỉ thấy thông báo cả tòa. |
| 32 | Đăng nhập `kythuat`, gọi `GET /facilities` và `GET /invoices`. | 189 thiết bị với trạng thái và `lastChange`; hóa đơn trả `403`. Hùng xem thiết bị thấy `lastChange: null`. |
| 33 | Kỹ thuật viên chuyển ELV-01 sang `BROKEN` và Admin chuyển sang `MAINTENANCE`, cùng `expectedStatus: "OPERATIONAL"`. | Một `200`, một `409 STATUS_CHANGED`. Chi tiết thiết bị có 2 dòng lịch sử, dòng mới nhất bằng trạng thái hiện tại. |
| 34 | Admin `POST /facilities` mã `CAM-01`, rồi gửi lại cùng mã. | `201` kèm 1 dòng lịch sử; lần sau `409 FACILITY_CODE_USED`. |
| 35 | Hùng đăng ký xe `30a-123.45` cho A0601; Admin duyệt và cấp vé tháng hiện tại hai lần. | `201 PENDING`, biển số `30A12345`; vé cấp lần đầu `201`, lần sau `200` và vẫn 1 vé. |
| 36 | `baove` cho xe `30A12345` vào B1-CAR ô C01, rồi cho vào lần nữa. | `201` vé `MONTHLY`; lần sau `409 VEHICLE_ALREADY_INSIDE`. |
| 37 | Cho xe vào đến khi B1-CAR còn 1 chỗ, rồi cho hai xe khách vào cùng lúc. | Một `201 TRIP_CAR`, một `409 AREA_FULL`; `GET /parking-areas` báo `available: 0`. |
| 38 | Gọi xe ra hai lần cho xe khách. | Cả hai `200`, `fee: "30000"`, cùng số phiếu; chỉ một lần thu. |
| 39 | Cho vé tháng hết hạn (sửa `valid_until` trong database), rồi cho xe `30A12345` ra. | `200`, `fee: "30000"`; ô C01 được giải phóng. |

Lấy ID tài khoản Lan từ `data.user.id` lúc đăng nhập. Xem [payload gán và chuyển chủ](api-guide.md#gán-và-chuyển-chủ-từ-desktop) để nhập đúng kiểu dữ liệu.

Khi sửa TypeScript, chạy `npm run typecheck` sau khi cài dependencies và tạo Prisma Client theo [README của BE](../README.md#chạy-backend-trực-tiếp-khi-sửa-mã). Khi sửa API, ghi lại các ca đã chạy, phiên bản hoặc commit, lỗi thực tế và kết quả mong đợi.

## Dọn môi trường thử

Lệnh sau xóa cả volume của project **`blue-moon-verify`**, nên chỉ dùng để bỏ dữ liệu thử đã tạo ở đầu trang.

```bash
docker compose -p blue-moon-verify -f database/local-db/compose.yaml --profile app down --volumes
```
