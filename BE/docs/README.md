# Tài liệu kỹ thuật Blue Moon Backend

Bản backend hiện tại hỗ trợ đăng nhập, gia hạn và đăng xuất phiên, đọc hồ sơ tài khoản, tạo, khóa và mở khóa tài khoản chủ nhà, xem căn hộ theo quyền, gán và chuyển chủ, quản lý hồ sơ cư dân và các lần vào/ra ở, nhập chỉ số điện nước và quản lý biểu phí. `/health` dùng để kiểm tra kết nối giữa Express và PostgreSQL.

| Muốn làm gì | Đọc ở đâu |
| --- | --- |
| Khởi động backend, chỉnh cổng và gửi request đầu tiên | [README của BE](../README.md) |
| Tìm code và hiểu cách backend xử lý một request | [Kiến trúc backend](architecture.md) |
| Tích hợp frontend hoặc gọi API trong Postman | [Hướng dẫn theo luồng](api-guide.md) · [Tra cứu fields, request và response](api-reference.md) · [OpenAPI](../contracts/openapi.yaml) |
| Hiểu schema, seed, lịch sử gán chủ và cư trú | [Database và vòng đời dữ liệu](database.md) |
| Xem bảng và theo dõi dữ liệu PostgreSQL trong PowerShell | [Hướng dẫn watch-database](watch-database.md) |
| Xác minh một thay đổi với dữ liệu thử riêng | [Kiểm tra backend](verification.md) |
| Đối chiếu tiền điện nước với kết quả tính tay | [Bộ dữ liệu tính tay](billing-dataset.md) |

Schema có các bảng phục vụ hóa đơn, thanh toán, bãi xe và những nghiệp vụ khác. Khi tích hợp, dùng các endpoint được liệt kê trong OpenAPI để xác định phần API đã có.
