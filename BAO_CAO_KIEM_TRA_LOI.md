# Báo cáo kiểm tra project Blue Moon

**Ngày kiểm tra** 18/12/2026

**Mã nguồn gốc** nhánh `main`, commit `8c58564`

**Phạm vi** BE (Express, TypeScript, Prisma), PostgreSQL và migration 002–015, FE cư dân, FE-Admin, hợp đồng API, cấu hình CI và phần simulator đang được phát triển trong working tree.

Kiểm tra bằng phân tích mã nguồn, đối chiếu API giữa các tầng, bộ test hiện có và các tình huống bổ sung trên PostgreSQL 18.6 riêng. Các phát hiện phía dưới ghi mức độ và điều kiện xảy ra. Không suy diễn rằng một lỗi đã được tái hiện nếu chỉ xác định qua đọc mã.

## Cập nhật kiểm tra ngày 21/12/2026

- BE đạt typecheck và 79/79 regression trên PostgreSQL 18.6 mới, áp đủ schema, migration và seed. Đã xử lý BM-01 đến BM-05, BM-14, BM-29 và giới hạn danh sách lượt đang gửi của BM-08. Lịch sử gửi xe vẫn giới hạn 200 lượt mỗi lần truy vấn.
- FE đạt analyzer và 24/24 test, FE-Admin đạt analyzer và 29/29 test, thư viện `fire_alert_ui` đạt analyzer và 2/2 test. Đã cập nhật test theo nội dung giao diện mới.
- Simulator qua kiểm tra cú pháp JavaScript và cấu hình Docker Compose. Chưa kiểm thử thủ công toàn bộ kịch bản simulator hay build app trên từng nền tảng.
- Các phát hiện bên dưới mô tả lần kiểm tra ban đầu. Các vấn đề nghiệp vụ còn lại cần được đối chiếu với phiên bản hiện hành và yêu cầu sản phẩm trước khi kết luận đã xử lý.

## 1. Kết quả kiểm tra tự động

| Kiểm tra | Kết quả |
| --- | --- |
| BE `npm run typecheck` | Thành công |
| PostgreSQL | Tạo schema, áp đủ 14 migration từ 002 đến 015, seed thành công |
| BE regression | 67/67 test đạt |
| FE Dart analyzer | Thành công, không có lỗi sau khi đồng bộ dependency |
| FE widget tests | 10/11 đạt, 1 lỗi tại `parking_test.dart:217` |
| FE-Admin Dart analyzer | Thành công, không có lỗi |
| FE-Admin widget tests | 12/12 đạt |
| Thử nghiệm bổ sung | Các tình huống được ghi trực tiếp trong từng phát hiện |

Máy đang dùng Node 22.14.0, còn `BE/.nvmrc` yêu cầu 24.22.0. Lần chạy `npm test` ban đầu gặp `ERR_UNKNOWN_FILE_EXTENSION` vì Node hiện tại chưa tự xử lý file TypeScript. Lần hồi quy thành công chạy bằng `node --experimental-strip-types --disable-warning=ExperimentalWarning --test 'test/*.test.mjs'`. FE ban đầu thiếu dependency `shared_preferences` ở cache local. Sau `flutter pub get` thành công, analyzer và test chạy được. Cả hai vấn đề môi trường đều tách biệt với lỗi nghiệp vụ.

### Mức độ

- **P1** — ảnh hưởng tính đúng đắn của tài chính, phiên người dùng hoặc luồng vận hành chính.
- **P2** — lỗi chức năng, đồng bộ, dữ liệu hiển thị hoặc giới hạn dẫn đến thao tác sai trong điều kiện cụ thể.
- **P3** — lỗi nhỏ, khả năng bảo trì hoặc khoảng trống kiểm thử.

## 2. Phát hiện ưu tiên cao

### BM-01 — Đổi biểu phí đồng thời với phát hành hóa đơn tạo hai mức giá khác nhau (P1, đã tái hiện)

**Vị trí** [fee.repository.ts:62](BE/src/repositories/fee.repository.ts#L62), [invoice.repository.ts:64](BE/src/repositories/invoice.repository.ts#L64), [invoice.repository.ts:139](BE/src/repositories/invoice.repository.ts#L139).

Transaction đổi đơn giá khóa `fee_type` rồi kiểm tra hóa đơn đã phát hành. Transaction phát hành chỉ khóa căn hộ và đọc đơn giá trước khi chèn các dòng hóa đơn. Hai thao tác có thể vượt qua kiểm tra với các snapshot giá khác nhau.

**Bằng chứng** Giữ khóa dòng fee_rate để cho API đổi giá chờ sau khi kiểm tra hóa đơn, chạy phát hành hóa đơn đồng thời rồi thả khóa. Cả hai API trả 201. Hóa đơn lưu 3.800 đồng/kWh, API chỉ số điện cùng kỳ trả 7.777 đồng/kWh.

**Hậu quả** Cư dân thấy giá điện trên bảng chỉ số khác với giá được tính vào hóa đơn. Quy tắc chặn thay đổi đơn giá ở kỳ đã phát hành bị vô hiệu hóa khi hai admin thao tác cùng lúc.

**Hướng sửa** Thống nhất cơ chế khóa các loại phí dùng trong hóa đơn và thứ tự khóa với luồng đổi đơn giá. Kiểm tra lại dữ liệu giá sau khóa. Giữ giá lịch sử nhất quán với hóa đơn đã phát hành.

### BM-02 — Bộ lọc giao dịch PENDING và EXPIRED trả sai dữ liệu (P1, đã tái hiện)

**Vị trí** [payment.repository.ts:299](BE/src/repositories/payment.repository.ts#L299), [payment.service.ts:39](BE/src/services/payment.service.ts#L39), [debt_payments_view.dart:292](FE-Admin/lib/features/billing/debt_payments_view.dart#L292).

Repository lọc theo trạng thái lưu trong DB. Service đổi giao dịch PENDING quá hạn thành EXPIRED khi trả JSON. Hai điều kiện sử dụng hai định nghĩa trạng thái.

**Bằng chứng** Tạo giao dịch, đặt thời hạn đã qua rồi gọi hai API lọc.

| Request | Kết quả nhận được đối với giao dịch thử |
| --- | --- |
| `GET /payments?status=PENDING` | Trả giao dịch có `status: "EXPIRED"` |
| `GET /payments?status=EXPIRED` | Không tìm thấy giao dịch |

**Hậu quả** Tab giao dịch quá hạn bỏ sót dữ liệu. Dashboard dùng số lượng kết quả PENDING làm số chờ xác nhận nên đếm thừa giao dịch đã hết hạn. Hàm confirmPayment trên simulator cũng tìm từ danh sách PENDING, nên có thể chọn giao dịch mô phỏng đã quá hạn.

**Hướng sửa** Dùng chung một điều kiện trạng thái hiệu lực theo cùng mốc thời gian cho query, dữ liệu trả về và tính số tiền giữ.

### BM-03 — Có thể xác nhận thanh toán cho hóa đơn đã hủy (P1, đã tái hiện với dữ liệu hủy trong DB)

**Vị trí** [payment.repository.ts:209](BE/src/repositories/payment.repository.ts#L209), [payment.repository.ts:230](BE/src/repositories/payment.repository.ts#L230).

Lúc tạo thanh toán, BE yêu cầu tài liệu là ISSUED. Lúc xác nhận chỉ kiểm tra tổng tiền đã thu không vượt tổng hóa đơn, bỏ qua `invoice.document_status`.

**Bằng chứng** Tạo giao dịch 100 đồng bằng API, chuyển hóa đơn sang CANCELLED trong PostgreSQL thử, sau đó gọi confirm. Backend trả 200, trạng thái SUCCEEDED.

**Hậu quả** Giao dịch được ghi nhận đã thu trong khi hóa đơn không còn phải trả. Hiện API chưa có chức năng hủy hóa đơn, nên lỗi xuất hiện khi dữ liệu đã hủy được nhập hoặc cập nhật từ DB, hoặc khi triển khai chức năng hủy sau này.

**Hướng sửa** Kiểm tra trạng thái từng hóa đơn trong cùng transaction, sau khóa invoice, trước khi xác nhận. Xác định cách xử lý khoản giữ khi hủy hóa đơn.

### BM-04 — Xác nhận thanh toán lấy thời gian trước khi chờ khóa hóa đơn (P1, đã tái hiện tình huống chờ quá hạn)

**Vị trí** [payment.repository.ts:223](BE/src/repositories/payment.repository.ts#L223).

`confirmPayment` lấy `now` và kiểm tra hạn giữ trước khi gọi `lockInvoices`. Nếu một giao dịch khác giữ khóa invoice đến sau thời hạn, code tiếp tục dùng mốc cũ cho kiểm tra và `confirmed_at`.

**Bằng chứng** Đặt giao dịch hết hạn sau khoảng 1,8 giây, làm API confirm chờ khóa invoice hơn 2 giây, rồi thả khóa. API vẫn trả 200 SUCCEEDED. `confirmedAt` mang thời điểm trước khi xác nhận thực tế hoàn tất.

**Hậu quả** Có thể chấp nhận giao dịch sau khi hệ thống đã coi khoản giữ hết hạn. Nếu giao dịch mới đã đặt giữ số dư trong khoảng đó, các khoản giữ có thể chồng chéo với khoản được xác nhận.

**Hướng sửa** Xác định thời điểm hiệu lực xác nhận trong nghiệp vụ, kiểm tra lại hạn và số dư sau khi lấy đủ khóa nếu thời hạn được tính đến lúc ghi nhận.

### BM-05 — Xem trước hóa đơn thành công nhưng phát hành lỗi 500 do tràn số (P1, đã tái hiện)

**Vị trí** [fee.service.ts:13](BE/src/services/fee.service.ts#L13), [utility-reading.service.ts:25](BE/src/services/utility-reading.service.ts#L25), [invoice.service.ts:47](BE/src/services/invoice.service.ts#L47), [schema.prisma:273](BE/prisma/schema.prisma#L273).

API cho đơn giá tối đa 14 chữ số nguyên và chỉ số điện nước tối đa 15 chữ số nguyên. Tích có thể vượt 22 chữ số nguyên của `invoice_item.line_amount NUMERIC(24,2)`.

**Bằng chứng** Đơn giá `99999999999999` và chỉ số mới `999999999999999` được API nhận. Preview trả 200 và `issuable: true`, nhưng phát hành trả 500 INTERNAL_ERROR.

**Hướng sửa** Đồng bộ giới hạn nhập với giới hạn của phép nhân và của DB. Preview phải dùng cùng kiểm tra miền giá trị với phát hành. Trả lỗi trường cụ thể.

### BM-06 — Phản hồi 401 đến muộn tạo refresh phiên lần nữa (P1, tái hiện bằng MockClient FE-Admin)

**Vị trí** [FE api_client.dart:146](FE/lib/core/api_client.dart#L146), [FE api_client.dart:175](FE/lib/core/api_client.dart#L175), [FE-Admin api_client.dart:164](FE-Admin/lib/core/api_client.dart#L164), [FE-Admin api_client.dart:193](FE-Admin/lib/core/api_client.dart#L193).

`_refreshInFlight` chỉ gộp các request trong thời gian một refresh đang chạy. Hai API cùng gửi access token A0. API thứ nhất trả 401, refresh xong thành A1. Khi API thứ hai trả 401 muộn, frontend khởi động refresh A1 thêm lần nữa thay vì nhận biết token đã thay đổi.

**Bằng chứng** Mock hai request với tốc độ trả 401 khác nhau. Cả hai request gốc dùng A0, nhưng có hai POST refresh thay vì một.

**Hậu quả** Mỗi đợt tải song song có thể xoay refresh token nhiều lần. Các response cũ kéo dài còn làm tăng khả năng request retry bị hết hạn, bị mất phiên hoặc lỗi mạng dù token mới đã được cấp.

**Hướng sửa** Ghi nhận access token và thế hệ phiên lúc gửi request. Khi nhận 401 từ token cũ, dùng token mới của cùng phiên để retry. Chỉ refresh nếu token được dùng vẫn là token hiện hành.

### BM-07 — Refresh đang chạy có thể ghi lại phiên sau khi logout (P1, tái hiện bằng MockClient FE-Admin)

**Vị trí** [FE api_client.dart:99](FE/lib/core/api_client.dart#L99), [FE api_client.dart:188](FE/lib/core/api_client.dart#L188), [FE-Admin api_client.dart:100](FE-Admin/lib/core/api_client.dart#L100), [FE-Admin api_client.dart:206](FE-Admin/lib/core/api_client.dart#L206).

Logout xóa session, nhưng refresh cũ khi nhận HTTP 200 vẫn gọi `session.save` mà không xác minh phiên hiện tại. Hai frontend có cùng cấu trúc xử lý.

**Bằng chứng** Cho request refresh chờ phản hồi, gọi logout và kiểm tra session rỗng. Sau đó trả HTTP 200 cho refresh đang chờ. Trạng thái `session.isLoggedIn` chuyển lại true. Với FE cư dân, việc save còn có thể ghi lại token xuống SharedPreferences.

**Hậu quả** Có thể hiển thị lại phiên cũ trong bộ nhớ; sau khi đăng nhập người khác, response cũ có thể chồng lên thông tin phiên mới. Máy chủ vẫn có thể từ chối token đã thu hồi, do đó đây là lỗi đồng bộ trạng thái client và có thể gây mất phiên, cần kiểm tra thêm luồng đổi người dùng.

**Hướng sửa** Gắn mọi request với thế hệ phiên, vô hiệu hóa response cũ khi logout hoặc login mới, và bảo đảm thao tác lưu/xóa phiên bền vững được tuần tự.

## 3. Phát hiện nghiệp vụ và dữ liệu

### BM-08 — Danh sách bãi xe bị cắt ở 200 lượt (P1, đã tái hiện)

**Vị trí** [parking.repository.ts:372](BE/src/repositories/parking.repository.ts#L372), [parking.repository.ts:380](BE/src/repositories/parking.repository.ts#L380).

API `GET /parking-sessions` có `take: 200` cố định, không có page, cursor hoặc thông tin tổng số trang. Bản đồ hiện có 231 ô ô tô, nên giới hạn này thấp hơn sức chứa thực tế.

**Bằng chứng** Tạo 201 lượt xe đang mở trong khu thử. API khu đỗ báo occupied = 201, API lượt xe chỉ trả 200. Xe có ID lượt cũ nhất vắng mặt. Vẫn có thể tìm xe bằng biển số riêng nếu biết biển số.

**Hậu quả** Nhân viên không thấy đầy đủ xe trong bãi và thiếu dữ liệu lịch sử. Dashboard bản đồ và bảng danh sách không khớp.

**Hướng sửa** Thêm phân trang và tổng số kết quả. Cập nhật UI để tải trang tiếp theo hoặc cung cấp tìm kiếm/lượt đang mở có giới hạn hợp lý.

### BM-09 — Duyệt xe tháng chưa có đường kết thúc hoặc hủy đăng ký (P2, xác định qua route và constraint)

**Vị trí** [parking.routes.ts:22](BE/src/routes/parking.routes.ts#L22), [parking.repository.ts:97](BE/src/repositories/parking.repository.ts#L97), [011_parking.sql:19](BE/database/local-db/migrations/011_parking.sql#L19).

DB có trạng thái CANCELLED và ENDED, nhưng API chỉ tạo, duyệt/từ chối đơn PENDING và cấp vé tháng. Đơn APPROVED bị index unique chặn tạo đơn khác của cùng xe, kể cả sau khi vé cũ hết hạn hoặc xe được chuyển nhượng.

**Hướng sửa** Bổ sung vòng đời kết thúc/hủy đơn với quy tắc thời gian, xử lý các vé sau ngày kết thúc và quyền thao tác. Kiểm tra cùng biển số có thể đăng ký lại sau khi đơn cũ đã đóng.

### BM-10 — Vé tháng hết hạn hoặc có hiệu lực trong tương lai vẫn hiển thị “Đang hiệu lực” (P2, xác định qua mã)

**Vị trí** [parking.service.ts:46](BE/src/services/parking.service.ts#L46), [parking_models.dart:41](FE/lib/features/parking/parking_models.dart#L41), [parking_screen.dart:343](FE/lib/features/parking/parking_screen.dart#L343).

BE trả `administrative_status` của vé thành field `status`. FE dịch ACTIVE thành “Đang hiệu lực”, hiển thị màu xanh mà không so sánh validFrom/validUntil. Một vé tháng sau hoặc vé tháng trước còn ACTIVE về mặt quản trị đều hiển thị trạng thái này.

**Hướng sửa** Tính hiệu lực từ trạng thái quản trị và khoảng `[validFrom, validUntil)`. Hiển thị riêng các tình trạng chưa tới hạn, đang hiệu lực, hết hạn, tạm khóa và đã hủy. Dùng giờ nghiệp vụ Việt Nam cho các mốc ngày.

### BM-11 — Kết quả phí gửi xe lượt và vé tháng có thể mâu thuẫn khi qua kỳ vé (P2, cần xác nhận quy định thu phí)

**Vị trí** [parking.repository.ts:327](BE/src/repositories/parking.repository.ts#L327), [parking.service.ts:56](BE/src/services/parking.service.ts#L56).

Check-in lưu ticket MONTHLY và liên kết vé tại thời điểm vào. Check-out kiểm tra có bất kỳ vé hợp lệ của xe ở thời điểm ra, sau đó có thể tính phí lượt, nhưng vẫn giữ nguyên ticket và monthlyPass ban đầu. API có thể trả phiên vé MONTHLY với phí lượt và vé cũ đã hết hạn. Xe vào không có vé rồi được cấp vé trong lúc đỗ cũng luôn chịu phí lượt do điều kiện session.monthly_pass_id.

**Hướng sửa** Chốt cách tính khi xe đi qua ranh giới tháng, khi được cấp vé trong thời gian đỗ và phân biệt vé lúc vào với căn cứ thu phí lúc ra. Hiển thị nguyên nhân thu phí rõ ràng cho nhân viên.

### BM-12 — Retry thay đổi trạng thái bỏ qua nội dung lý do (P2, đã tái hiện với thiết bị)

**Vị trí** [facility.repository.ts:110](BE/src/repositories/facility.repository.ts#L110), [service-request.repository.ts:155](BE/src/repositories/service-request.repository.ts#L155), [utility-reading.service.ts:159](BE/src/services/utility-reading.service.ts#L159), [payment.repository.ts:280](BE/src/repositories/payment.repository.ts#L280), [parking.repository.ts:97](BE/src/repositories/parking.repository.ts#L97).

Một số luồng xác định retry chỉ dựa trên status hoặc chỉ số và actor, bỏ qua trường note/reason hoặc điều kiện trạng thái trước. Chẳng hạn cập nhật thiết bị OPERATIONAL → BROKEN, sau đó gửi cùng trạng thái với lý do khác, cả hai nhận HTTP 200 nhưng lý do thứ hai bị bỏ.

**Bằng chứng** API thiết bị lần đầu note = `first reason`, lần hai = `different reason`. Hai lần đều 200, dữ liệu trả về lần hai vẫn là `first reason`.

**Hướng sửa** Quy định rõ trường nào thuộc nội dung định danh của yêu cầu. Với thay đổi nội dung cùng trạng thái, dùng API chỉnh sửa tương ứng hoặc trả xung đột. Với phản ánh, tìm dòng STATUS_CHANGED cụ thể và so khớp previousStatus, actor, note.

### BM-13 — Chuyển/gán chủ có thể chồng chéo thao tác khóa tài khoản (P2, nguy cơ đồng thời qua mã)

**Vị trí** [ownership.repository.ts:57](BE/src/repositories/ownership.repository.ts#L57), [ownership.repository.ts:144](BE/src/repositories/ownership.repository.ts#L144), [account.repository.ts:62](BE/src/repositories/account.repository.ts#L62).

Gán/chuyển chủ khóa căn hộ nhưng chỉ đọc tài khoản HOMEOWNER đang ACTIVE. Trong khi đó khóa tài khoản lấy khóa riêng trên user_account. Admin có thể đọc tài khoản ACTIVE, admin khác khóa tài khoản, sau đó gán chủ vẫn ghi thành công.

**Hướng sửa** Tuần tự hóa kiểm tra trạng thái của tài khoản nhận với thao tác khóa tài khoản, dùng thứ tự khóa nhất quán. Làm rõ cách xử lý căn hộ của chủ đã bị khóa sau khi gán hợp lệ.

### BM-14 — Tổng tiền thanh toán gộp có thể vượt miền lưu trữ DB (P2, xác định qua giới hạn mã và schema)

**Vị trí** [payment.service.ts:29](BE/src/services/payment.service.ts#L29), [payment.repository.ts:169](BE/src/repositories/payment.repository.ts#L169), [schema.prisma:445](BE/prisma/schema.prisma#L445).

Mỗi allocation cho tối đa 16 chữ số, và yêu cầu cho 50 allocation. Tổng của nhiều allocation có thể vượt 16 chữ số nguyên dành cho `payment.amount NUMERIC(18,2)`, mặc dù từng khoản còn trong công nợ cho phép.

**Hướng sửa** Kiểm tra tổng trên Decimal trước khi tạo payment hoặc dùng cùng miền số thích hợp ở đầu vào, bảng payment và dòng allocation.

### BM-15 — Bản nháp thông báo có thể bị xóa hạn khi sửa trên Admin (P2, xác định từ hợp đồng dữ liệu)

**Vị trí** [announcements_view.dart:379](FE-Admin/lib/features/operations/announcements_view.dart#L379), [operations_models.dart:179](FE-Admin/lib/features/operations/operations_models.dart#L179), [announcement.service.ts:74](BE/src/services/announcement.service.ts#L74).

Model admin đọc expiresAt, nhưng form sửa chỉ gửi title, content, audience và apartmentIds. API PUT là cập nhật toàn bộ, trường expiresAt vắng mặt được gán null. Nếu một thông báo có hạn được tạo từ API, chỉnh tiêu đề trên Admin sẽ vô tình xóa hạn và thông báo có thể hiển thị vô thời hạn.

**Hướng sửa** Giữ giá trị expiresAt khi sửa và cho phép xem/chỉnh hạn. Làm rõ hợp đồng PUT/PATCH.

### BM-16 — Hai màn hình cùng quản lý dữ liệu nhưng có thể dùng phạm vi thời gian khác nhau (P2, xác định qua mã)

**Vị trí** [utility-reading.service.ts:36](BE/src/services/utility-reading.service.ts#L36), [invoice.repository.ts:64](BE/src/repositories/invoice.repository.ts#L64), [invoice.service.ts:53](BE/src/services/invoice.service.ts#L53).

Hóa đơn chỉ dùng fee_type đang ACTIVE ở thời điểm phát hành, còn API chỉ số tính phí dựa trên lịch sử rate theo code. Nếu một loại phí bị đánh dấu INACTIVE sau kỳ sử dụng cũ, phát hành muộn cho kỳ đó có thể bỏ qua khoản phí mà màn hình chỉ số vẫn hiển thị. Nếu loại phí bắt buộc bị thiếu hoàn toàn, buildInvoiceLines cũng tiếp tục bỏ qua thay vì báo thiếu.

**Hướng sửa** Chốt danh sách khoản phí bắt buộc theo kỳ, xác định hiệu lực của loại phí theo ngày. Báo lỗi dữ liệu cấu hình nếu một khoản bắt buộc bị thiếu.

## 4. Phát hiện frontend và chồng chéo luồng xử lý

### BM-17 — Dữ liệu điện nước của căn trước có thể xuất hiện dưới căn vừa chọn (P2, nguy cơ đồng thời qua mã)

**Vị trí** [utilities_view.dart:95](FE-Admin/lib/features/utilities/utilities_view.dart#L95), [utilities_view.dart:305](FE-Admin/lib/features/utilities/utilities_view.dart#L305).

Người dùng chọn căn A rồi chọn căn B trước khi API căn A trả về. Mọi response đều ghi vào cùng `_readings` và tắt `_loadingReadings`. Nếu response A đến sau B, giao diện đang chọn B nhưng danh sách có thể là của A. Nút sửa dùng căn đang chọn để gọi API sửa ID chỉ số lấy từ danh sách.

Mẫu tương tự xuất hiện ở [invoices_view.dart:71](FE-Admin/lib/features/billing/invoices_view.dart#L71), [parking_view.dart:124](FE-Admin/lib/features/operations/parking_view.dart#L124), [accounts_view.dart:93](FE-Admin/lib/features/accounts/accounts_view.dart#L93) khi đổi bộ lọc nhanh.

**Hướng sửa** Gắn request ID hoặc snapshot bộ lọc với lần tải, chỉ nhận response mới nhất của trường đang chọn. Nút sửa phải lấy apartmentId từ dữ liệu hàng đã tải.

### BM-18 — FE hiển thị lỗi trường trống do dùng sai key JSON (P2, xác định qua mã)

**Vị trí** [error-handler.ts:3](BE/src/middleware/error-handler.ts#L3), [FE api_client.dart:237](FE/lib/core/api_client.dart#L237), [FE-Admin api_client.dart:13](FE-Admin/lib/core/api_client.dart#L13).

Backend trả `fields[]` gồm `field` và `reason`, còn FE cư dân lấy `item['message']`. FE-Admin đọc đúng `reason`. Kết quả detailedMessage ở FE có thể hiển thị đúng tên trường nhưng bỏ mất nguyên nhân lỗi, ví dụ quá số dư hoặc thiếu kỳ.

**Hướng sửa** Dùng model lỗi API chung với `reason`, ánh xạ mã lỗi sang thông báo tiếng Việt. Có test sử dụng đúng payload BE trả về.

### BM-19 — FE cho hủy cả khoản thanh toán người khác tạo (P2, xác định qua mã)

**Vị trí** [payment_detail_screen.dart:185](FE/lib/features/billing/payment_detail_screen.dart#L185), [billing_models.dart:220](FE/lib/features/billing/billing_models.dart#L220), [payment.repository.ts:263](BE/src/repositories/payment.repository.ts#L263).

Giao diện chỉ kiểm tra payment.isPending để hiện nút hủy. Backend yêu cầu tài khoản khởi tạo và quyền hiện tại đối với toàn bộ allocation của giao dịch. Với thanh toán của admin hoặc giao dịch chung bị tách quyền sau chuyển căn, cư dân thấy nút hủy nhưng thao tác trả 404.

**Hướng sửa** Trả khả năng `canCancel` đã tính theo quyền cho người đang xem, FE dùng trực tiếp giá trị này.

### BM-20 — Retry thanh toán gộp trên FE không giữ cùng mã giao dịch (P2, xác định qua mã)

**Vị trí** [billing_tab.dart:193](FE/lib/features/billing/billing_tab.dart#L193), [billing_tab.dart:198](FE/lib/features/billing/billing_tab.dart#L198), [billing_models.dart:300](FE/lib/features/billing/billing_models.dart#L300), [invoice_detail_screen.dart:460](FE/lib/features/billing/invoice_detail_screen.dart#L460).

Mỗi lần submit thanh toán gộp tạo reference mới. Nếu backend đã lưu payment nhưng frontend timeout, gửi lại tạo mã khác và mất cơ chế chống lặp của BE. Thanh toán một hóa đơn đã giữ reference trong vòng đời form, vì vậy hai luồng retry xử lý không đồng nhất. Với khoản gộp giữ toàn bộ số còn trả, BE thường sẽ từ chối lần sau vì vượt số có thể trả, nhưng client khó xác định giao dịch trước đã thành công.

**Hướng sửa** Sinh và lưu reference khi tạo thao tác thanh toán gộp. Retry dùng cùng reference và dữ liệu gốc tới khi nhận kết quả xác định.

### BM-21 — Hai frontend có thể gửi nhiều yêu cầu đăng nhập từ phím Enter (P2, xác định qua mã)

**Vị trí** [FE login_screen.dart:29](FE/lib/features/auth/login_screen.dart#L29), [FE login_screen.dart:174](FE/lib/features/auth/login_screen.dart#L174), [FE-Admin login_screen.dart:29](FE-Admin/lib/features/auth/login_screen.dart#L29), [FE-Admin login_screen.dart:253](FE-Admin/lib/features/auth/login_screen.dart#L253).

Nút đăng nhập bị disable khi loading, nhưng `onFieldSubmitted` luôn gọi _handleLogin và hàm không kiểm tra _isLoading lúc bắt đầu. Bấm Enter liên tiếp có thể tạo nhiều phiên, nhiều lần điều hướng và response đến muộn ghi chồng session.

**Hướng sửa** Kiểm tra trạng thái gửi trong chính handler, và vô hiệu hóa cả hành động bàn phím khi gửi.

### BM-22 — Số thông báo chưa đọc có hai nguồn cập nhật độc lập (P2, nguy cơ đồng bộ qua mã)

**Vị trí** [resident_home_screen.dart:83](FE/lib/features/home/resident_home_screen.dart#L83), [announcements_tab.dart:41](FE/lib/features/announcements/announcements_tab.dart#L41).

Trang chủ lấy đồng thời/tuần tự announcements và alerts, còn AnnouncementsTab tự tải lại rồi báo tổng chưa đọc lên cha sau từng request. Hai nơi có thể đếm trên dữ liệu ở các thời điểm khác nhau, đặc biệt khi đánh dấu đã đọc, tải lỗi một nguồn hoặc đổi tab nhanh.

**Hướng sửa** Dùng một nguồn trạng thái thông báo, hoặc chỉ báo tổng sau khi cả nguồn cần thiết đã hồi đáp và kiểm soát thời điểm đồng bộ. Giữ dữ liệu hợp lệ trước đó khi một API lỗi.

### BM-23 — Trường ngày theo thiết bị và ngày nghiệp vụ có thể lệch nhau (P2, điều kiện thiết bị ngoài múi giờ Việt Nam)

**Vị trí** [date_formatters.dart:23](FE/lib/core/date_formatters.dart#L23), [create_parking_registration_screen.dart:31](FE/lib/features/parking/create_parking_registration_screen.dart#L31), [inputs.ts:47](BE/src/utils/inputs.ts#L47), [parking.test.mjs:197](BE/test/parking.test.mjs#L197).

BE dùng ngày Việt Nam và các khoảng vé tháng theo UTC+7. FE lấy `DateTime.now()` theo máy, và format mốc ISO UTC theo local. Nếu thiết bị đặt UTC hoặc một múi giờ khác, vé bắt đầu 1/12 tại Việt Nam có thể được hiển thị thành 30/11; ngày chọn mặc định còn có thể bị BE từ chối là ngày trong quá khứ.

**Hướng sửa** Chuẩn hóa ngày nghiệp vụ và thời gian vé tháng theo Asia/Ho_Chi_Minh tại cả hai frontend.

## 5. Bản đồ vận hành, phân quyền và simulator

### BM-24 — Vai trò kỹ thuật viên/bảo vệ không có điểm đăng nhập trên hai frontend hiện có (P2, xác định từ tích hợp)

BE cho phép TECHNICIAN cập nhật trạng thái thiết bị và GUARD vận hành cổng xe. FE cư dân chỉ cho HOMEOWNER, FE-Admin chỉ cho ADMIN. Hai vai trò nhân viên đăng nhập API hợp lệ nhưng bị UI logout ngay.

**Vị trí** [facility.service.ts:13](BE/src/services/facility.service.ts#L13), [parking.service.ts:21](BE/src/services/parking.service.ts#L21), [FE login_screen.dart:43](FE/lib/features/auth/login_screen.dart#L43), [FE-Admin login_screen.dart:43](FE-Admin/lib/features/auth/login_screen.dart#L43).

Nếu các vai trò trên thuộc phạm vi nghiệm thu, cần thêm giao diện theo vai trò và giới hạn quyền từng phân hệ. Nếu nghiệp vụ chỉ demo bằng admin, đây là chức năng còn thiếu ngoài phạm vi demo hiện tại.

### BM-25 — Bản đồ căn hộ có thể bỏ mất một căn nếu hai mã alias cùng tồn tại (P2, dữ liệu phụ thuộc quy ước mã)

**Vị trí** [operation-map.repository.ts:75](BE/src/repositories/operation-map.repository.ts#L75), [operation-map.repository.ts:140](BE/src/repositories/operation-map.repository.ts#L140).

Một slot nhận một trong hai mã, ví dụ A0601 hoặc A601, và ưu tiên mã mới. DB unique theo apartment_number nên vẫn lưu được cả A0601 lẫn A601 như hai dòng. Bản đồ chỉ chọn một, dù danh sách quản lý căn hộ thấy cả hai. API bản đồ cũ còn dùng danh sách thiết bị hard-code riêng.

**Hướng sửa** Chốt quy ước mã chính, đối soát trùng alias hoặc dùng bảng ánh xạ slot có uniqueness. Dùng một mô hình vị trí thiết bị và căn cho cả hai API bản đồ.

### BM-26 — Simulator có thể mô phỏng thiết bị mà bản đồ không hiển thị (P2, phát hiện trên working tree đang thay đổi)

**Vị trí** [simulator.routes.ts:15](BE/src/routes/simulator.routes.ts#L15), [simulator.routes.ts:46](BE/src/routes/simulator.routes.ts#L46), [operation-map.repository.ts:80](BE/src/repositories/operation-map.repository.ts#L80).

Simulator liệt kê và cho bắt đầu sự kiện với mọi thiết bị FIRE_SAFETY. Bản đồ tầng chỉ lấy các mã chuông dạng BC-xx-01 đến BC-xx-04 trong tầng 6–25. Thiết bị FIRE-01 hoặc mã ngoài danh sách có thể tạo sự kiện thành công nhưng không xuất hiện trên bản đồ mới.

Thêm nữa, FE-Admin tải bản đồ tầng bằng Future khi mở hoặc bấm cập nhật, chưa tự tải lại theo sự kiện mô phỏng. Màn hình đang mở cần refresh thì mới thấy màu trạng thái mới.

**Hướng sửa** Dùng cùng danh mục điểm chuông giữa simulator và bản đồ, hoặc hiển thị danh sách thiết bị không có vị trí. Nếu demo yêu cầu thay đổi trực tiếp, bổ sung cơ chế cập nhật theo thời gian hoặc sự kiện. Phần simulator chưa được kiểm thử động vì xuất hiện trong working tree khi audit đang diễn ra.

## 6. Kiểm thử và các lỗi nhỏ

### BM-27 — Widget test đăng ký gửi xe thất bại tại assertion tìm biển số (P3, tái hiện ở bộ test FE)

**Vị trí** [parking_test.dart:217](FE/test/parking_test.dart#L217), [parking_screen.dart:231](FE/lib/features/parking/parking_screen.dart#L231).

Test đã kiểm tra payload gửi đi đúng biển số thô và loại CAR. Assertion cuối tìm đúng nguyên văn `30A88899`, còn widget thực hiển thị Text.rich có biển số kèm ` · Căn A101`. Trong bản test tạm, tìm chuỗi đầy đủ `30A88899 · Căn A101` thì ca kiểm thử đạt và kiểm tra trạng thái “Chờ duyệt” cũng thành công. Dùng finder chứa biển số mà không giới hạn nội dung còn có thể khớp snackbar vừa tạo xe.

**Hướng sửa** Kiểm tra cả nội dung biển số và căn hộ trong Text.rich, hoặc giới hạn finder chứa biển số trong thẻ đăng ký. Giữ kiểm tra trạng thái “Chờ duyệt” để bảo đảm cập nhật danh sách sau tạo.

### BM-28 — CI hiện chỉ kiểm tra backend (P3, xác định qua workflow)

**Vị trí** [.github/workflows/ci.yml](.github/workflows/ci.yml).

Workflow gồm backend Ubuntu và backend Windows. Không có job Flutter analyze/test cho FE hoặc FE-Admin. Vì vậy lỗi widget test ở BM-27 không được chặn bởi CI hiện tại.

**Hướng sửa** Bổ sung job Flutter cho hai app với SDK đáp ứng pubspec và chạy analyzer, widget tests. Giữ lockfile của mỗi app.

### BM-29 — Một số API trả thành công với bộ lọc thời gian không hợp lệ về thứ tự (P3, xác định qua mã)

**Vị trí** [utility-reading.service.ts:106](BE/src/services/utility-reading.service.ts#L106).

API đọc điện nước chỉ kiểm tra định dạng from và to. Khi from > to, repository dùng đồng thời gte/lte nên danh sách rỗng và HTTP 200, gây hiểu nhầm rằng không có chỉ số.

**Hướng sửa** Kiểm tra thứ tự kỳ và trả thông báo lỗi trường phù hợp. FE-Admin và FE nên kiểm tra đồng nhất.

## 7. Phát hiện bổ sung trong simulator

### BM-30 — Kịch bản gửi xe simulator có thể thao tác trên lượt đã đóng sau khi tạm dừng (P2, xác định qua mã mới)

**Vị trí** [app.js](simulator/public/app.js).

Kịch bản check-in lưu kết quả lượt gửi vào context và bước check-out ưu tiên dùng context.session. README cho phép tạm dừng, thao tác tay rồi tiếp tục. Nếu sau bước vào bãi, người dùng tạm dừng, cho xe ra thủ công rồi cho cùng xe vào lại, context vẫn chứa lượt đã đóng cũ. Bước xe ra khi tiếp tục gọi check-out cho lượt cũ. BE trả thành công theo quy tắc idempotent, trong khi lượt mới vẫn đang mở.

**Hướng sửa** Khi tiếp tục kịch bản, kiểm tra lại lượt mở theo biển số và xác minh với ID trong context. Nếu đã thay đổi, báo xung đột hoặc chọn lượt hiện hành theo quy tắc kịch bản, tránh ghi sai trạng thái thành công.

## 8. Các quy tắc nghiệp vụ cần thống nhất

Các điểm dưới đây có thể là hành vi được thiết kế có chủ đích. Nghiệp vụ cần quyết định trước khi thay đổi mã.

| Nội dung | Hiện trạng |
| --- | --- |
| Vé tháng cấp sau khi phát hành hóa đơn | DB giữ invoice_item_id null, chưa có luồng đối soát thu phí bổ sung. README/backend docs đã ghi rõ. |
| Chuyển chủ căn hộ | Hóa đơn, phản ánh và công nợ đi theo chủ hiện tại. Đăng ký gửi xe lại thuộc người nộp cũ và phí vé tháng tính theo căn đã đăng ký. Cần quyết định ai chịu phí các vé tháng phát sinh sau chuyển chủ. |
| Trạng thái mua bán, bàn giao và sở hữu | Các trạng thái độc lập, regression chủ đích cho phép UNSOLD + HANDED_OVER. Cần xác định các trạng thái nào được phép gán chủ, cư trú và phát hành phí trong phạm vi sản phẩm. |
| Cảnh báo vận hành | API inbox cư dân hiện chỉ lấy PAYMENT_DUE. Quy định demo báo cháy cho cư dân cần được xác nhận nếu muốn thông báo FIRE xuất hiện trên FE. |
| Triển khai | URL HTTP và Android cleartext phục vụ demo LAN. Nếu triển khai dữ liệu thật cần HTTPS, lưu token phù hợp với môi trường và chính sách phiên thống nhất. |

## 9. Kế hoạch ưu tiên xử lý

1. Sửa các xung đột về phí, phát hành hóa đơn, lọc và xác nhận thanh toán (BM-01 đến BM-05) kèm hồi quy đồng thời.
2. Sửa quản lý phiên ở cả hai frontend (BM-06, BM-07, BM-21), sau đó kiểm tra logout, đăng nhập liên tiếp và nhiều request 401 đồng thời.
3. Sửa danh sách lượt xe, vòng đời vé tháng và hiển thị hiệu lực (BM-08 đến BM-11).
4. Sửa các sai lệch FE–BE, race khi đổi bộ lọc, xử lý lý do thao tác và dữ liệu lưu trong form.
5. Chốt nghiệp vụ chuyển chủ, vai trò nhân viên, trạng thái căn hộ và xử lý cảnh báo. Đồng bộ bản đồ và simulator.
6. Bổ sung CI cho FE/FE-Admin và kiểm thử end-to-end đầy đủ bằng backend thật, hai frontend, Android và Windows.

## 10. Giới hạn của kết quả

- Các test backend chạy trên PostgreSQL mới và không sử dụng cơ sở dữ liệu demo đang hoạt động.
- Widget tests dùng MockClient. Các test này chưa xác nhận toàn bộ kết nối Android/Windows với backend thật, hiệu năng ở quy mô lớn hoặc triển khai qua mạng LAN.
- Mã simulator được thêm và cập nhật trong working tree khi audit đang diễn ra. Phát hiện liên quan chỉ phản ánh snapshot quan sát được.
- Các tình huống bổ sung nhằm chứng minh lỗi dùng dữ liệu thử và mock. Các file test tạm thời không được giữ trong diff project.
- Đây là báo cáo rà soát và phân loại lỗi. Cần kiểm tra lại toàn bộ suite sau khi triển khai các thay đổi sửa lỗi.
