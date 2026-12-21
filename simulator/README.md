# Blue Moon Data Simulator

Tiến trình Node.js độc lập, sử dụng API nghiệp vụ đang có của Blue Moon.

## Khởi động trên Docker

Chạy từ thư mục gốc repository:

```powershell
docker compose -f BE/database/local-db/compose.yaml --profile app --profile simulator up --build -d --wait
```

Project `blue-moon-data-sim` chạy cả database, backend và simulator dùng chung volume `blue-moon-data-sim_postgres_data`. API nghe ở `http://127.0.0.1:3000/api/v1` và PostgreSQL nghe cổng `55432`. Android emulator dùng `http://10.0.2.2:3000/api/v1`.

Nếu app cũ đang dùng cổng 3001 hoặc công cụ SQL dùng 55433, có thể giữ hai địa chỉ đó bằng lệnh tương thích dưới đây. Chúng trỏ vào cùng backend và database.

```powershell
docker compose -f BE/database/local-db/compose.yaml -f simulator/compose.yaml --profile app up --build -d --wait
```

Chạy FE-Admin trên Windows từ thư mục gốc:

```powershell
cd FE-Admin
flutter run -d windows --dart-define=API_BASE_URL=http://127.0.0.1:3000/api/v1
```

Đăng nhập `admin` bằng mật khẩu mẫu `BlueMoonLocal!2026`. Mở **Quản lý Gửi xe → Khu đỗ & Lượt xe** để xem các lượt gửi và bấm nút làm mới để cập nhật. Sơ đồ hầm có nút làm mới trạng thái ô đỗ.

Xem các bản ghi giả lập thay đổi trực tiếp trong PowerShell:

```powershell
.\BE\watch-database.ps1 -Port 55432 -Table parking_session,parking_space_usage,utility_reading
```

Điều khiển tiến trình giả lập bằng PowerShell từ thư mục gốc, có trạng thái các container và log tự làm mới:

```powershell
.\simulator\watch-simulator.ps1
```

Nhấn **S** để chạy, **D** để dừng phát sự kiện, **Q** để thoát màn hình điều khiển. Dữ liệu đã gửi vẫn lưu trong PostgreSQL và backend demo vẫn phục vụ FE-Admin khi dừng simulator.

Cũng có thể điều khiển trực tiếp từ dòng lệnh:

```powershell
.\simulator\watch-simulator.ps1 -Action Stop
.\simulator\watch-simulator.ps1 -Action Start
.\simulator\watch-simulator.ps1 -Action Status
.\simulator\watch-simulator.ps1 -Action Logs
```

Dùng `-Action Start -Build` khi cần build lại code simulator. Tắt toàn bộ stack bằng Docker Compose `down` sẽ giữ volume demo.

## Hành vi mặc định

- Khi khởi động, simulator bổ sung hãng và màu cho 160 biển số mẫu qua API `POST /parking-vehicles`. Hãng và màu được chọn ổn định theo biển số, từ các hãng ô tô phổ biến ở Việt Nam như VinFast, Toyota, Hyundai, Mitsubishi, Ford, Kia, Mazda và Honda. Hồ sơ xe đã có thông tin được giữ nguyên. [Tham khảo thị trường ô tô Việt Nam](https://vietnamnet.vn/en/vietnam-s-auto-market-winners-and-losers-in-h1-2026-2535475.html).
- Nếu loại phí `PARKING_MONTHLY` chưa có đơn giá, simulator tạo mức mẫu 1.200.000 đồng/vé/tháng, hiệu lực từ ngày 1 của tháng hiện tại. Đây là mức mô phỏng trong khoảng phí gửi ô tô tham khảo tại chung cư Việt Nam. Các biểu phí đã cấu hình được giữ nguyên. [Tham khảo phí gửi xe chung cư](https://market.vinhomes.vn/blog/chi-phi-o-chung-cu-moi-thang-bao-gom-nhung-gi).
- Luồng xe vào và luồng xe ra có bộ hẹn giờ độc lập, mỗi luồng tự chọn khoảng nghỉ 5–10 giây sau từng bước. Luồng vào chọn một biển số đang ở ngoài trong nhóm `30A-200.01`–`30A-201.60` và một ô đỗ ô tô trống; luồng ra chọn ngẫu nhiên một xe giả lập còn nằm trong bãi. Database mới đã có 115 xe từ seed (77 xe vé tháng, 38 xe vé lượt); Simulator tiếp tục mô phỏng các xe này cùng những xe còn lại. Nếu một luồng thiếu xe hoặc ô đỗ phù hợp, nó chờ đến nhịp riêng tiếp theo. Khi số xe đang đỗ thấp hơn `SIM_INITIAL_PARKED`, Simulator bổ sung cho đủ ngưỡng trước khi chạy bộ hẹn giờ. Tất cả lượt gửi và thu phí tiếp theo được ghi qua API check-in/check-out.
- Sau mỗi 30 giây, chốt điện và nước cho A0601 và A0602, với 3 kỳ đã kết thúc gần nhất. Chỉ số tích lũy kỳ sau nối chỉ số kỳ trước. Những kỳ đã lưu được nhận diện và giữ nguyên khi chạy lại. Mỗi kỳ hiển thị tổng hóa đơn xem trước và các khoản còn thiếu trong log để Admin phát hành. Sau kỳ thứ ba, công tơ dừng chốt; bãi xe vẫn tiếp tục.
- Để thử trường hợp thiếu số nước, đặt `SIM_SKIP_LAST_WATER_FOR=A0602` trước khi chạy. Khởi động lại với biến này bỏ trống sẽ gửi bù kỳ cuối. Dùng database demo mới nếu muốn tạo tình huống thiếu dữ liệu từ đầu.

## Cấu hình tùy chọn

| Biến môi trường | Mặc định |
| --- | --- |
| `SIM_APARTMENTS` | `A0601,A0602` |
| `SIM_MONTHS` | `3` kỳ |
| `SIM_MONTH_SECONDS` | `30` giây/kỳ |
| `SIM_START_PERIOD` | Tự chọn để kết thúc ở tháng trước tháng hiện tại, định dạng `YYYY-MM` |
| `SIM_PARKING_CYCLES` | `0` (chạy liên tục), số dương giới hạn số lượt ra |
| `SIM_INITIAL_PARKED` | Ngưỡng tối thiểu `5` xe mẫu khi khởi động, có thể đặt từ 0 đến 160 |
| `SIM_MONTHLY_PARKING_RATE` | `1200000` đồng/vé/tháng khi chưa có đơn giá vé tháng |
| `SIM_SKIP_LAST_WATER_FOR` | Rỗng, mặc định gửi đầy đủ chỉ số |
| `SIM_USERNAME`, `SIM_PASSWORD` | Tài khoản Admin của seed demo |
| `BLUE_MOON_API_PORT`, `BLUE_MOON_DB_PORT` | `3000`, `55432` |
| `SIM_API_PORT`, `SIM_DB_PORT` | Cổng tương thích `3001`, `55433` khi dùng file `simulator/compose.yaml` |

Sửa biến bằng PowerShell, ví dụ `$env:SIM_MONTH_SECONDS='5'`, rồi chạy lại lệnh `up` để cập nhật cấu hình container.

Có thể chạy trực tiếp trên Node.js 22+ khi API demo đã hoạt động:

```powershell
node simulator/index.mjs
```

Tiến trình chạy trực tiếp dùng API chung ở cổng 3000. Đặt `SIM_API_URL` nếu muốn chọn một backend demo khác và cấu hình tài khoản tương ứng. Dùng Ctrl+C để dừng. Các dữ liệu đã gửi được lưu trong PostgreSQL của backend đã chọn.
