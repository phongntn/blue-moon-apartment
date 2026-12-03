# Tài liệu kỹ thuật Blue Moon Backend

Bản backend hiện tại hỗ trợ đăng nhập, đọc hồ sơ tài khoản, xem căn hộ theo quyền, gán chủ lần đầu và chuyển chủ. `/health` dùng để kiểm tra kết nối giữa Express và PostgreSQL.

| Muốn làm gì | Đọc ở đâu |
| --- | --- |
| Khởi động backend, chỉnh cổng và gửi request đầu tiên | [README của BE](../README.md) |
| Tìm code và hiểu cách backend xử lý một request | [Kiến trúc backend](architecture.md) |
| Tích hợp frontend hoặc gọi API trong Postman | [Hướng dẫn tích hợp API](api-guide.md) và [OpenAPI](../contracts/openapi.yaml) |
| Hiểu schema, seed và lịch sử gán chủ | [Database và vòng đời dữ liệu](database.md) |
| Xác minh một thay đổi với dữ liệu thử riêng | [Kiểm tra backend](verification.md) |

Schema có các bảng phục vụ hóa đơn, thanh toán, bãi xe và những nghiệp vụ khác. Khi tích hợp, dùng các endpoint được liệt kê trong OpenAPI để xác định phần API đã có.
