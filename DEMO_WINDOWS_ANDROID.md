# Bàn giao demo Blue Moon trên Windows và Android emulator

Dùng một máy Windows chạy Docker Desktop, app quản trị Windows và Android Studio Emulator. Hai app dùng chung Backend và dữ liệu mẫu. Chạy các lệnh trong PowerShell.

## 1. Chuẩn bị

- Docker Desktop ở chế độ **Linux containers**. Kiểm tra `docker compose version`.
- Flutter **3.50.2**, Visual Studio có workload **Desktop development with C++**, Android Studio và JDK 21. Cài Android SDK Platform 36, Platform-Tools, NDK `28.2.13676358` và chấp nhận SDK licenses. Kiểm tra mục Windows và Android bằng `flutter doctor -v`.
- Tạo AVD Android **x86_64** có tăng tốc phần cứng. Boot AVD và kiểm tra bằng `flutter devices`.
- Ghi kết quả `git rev-parse HEAD` vào biên bản bàn giao cùng phiên bản Flutter, bản Windows và APK. Với bản có sửa đổi local, ghi thêm trạng thái `git status --short` để tránh nhầm với commit đã lưu.

## 2. Chạy Backend

Từ thư mục gốc repo:

```powershell
Set-Location BE
$env:BLUE_MOON_API_PORT = '3000'
$env:BLUE_MOON_DB_PORT = '55432'
$compose = @('-p', 'blue-moon-windows-demo', '-f', 'database/local-db/compose.yaml', '--profile', 'app')
docker compose @compose up --build -d --wait
Invoke-RestMethod "http://127.0.0.1:$($env:BLUE_MOON_API_PORT)/health"
```

Kết quả phải có `status = ok` và `database = connected`. Nếu cổng đang bận, đổi cổng tương ứng trước khi chạy và dùng cùng cổng API khi build hai app. Mỗi tên Compose project có volume riêng. Dùng tên project mới khi cần diễn tập lại với dữ liệu trống.

Để có bản đồ tầng 6–25 và tài khoản Hùng nhiều căn, chạy thêm một lần trên volume demo mới từ `BE/`:

```powershell
docker compose @compose cp database/local-db/seed-operation-map-preview.sql db:/tmp/seed-operation-map-preview.sql
docker compose @compose exec -T db psql -X -U blue_moon -d blue_moon -v ON_ERROR_STOP=1 -f /tmp/seed-operation-map-preview.sql
```

Dùng `admin` trên Desktop, `hung` trên Android và `lan` cho ca chủ nhà chưa có căn. Xem [mật khẩu và tài khoản mẫu](BE/database/local-db/README.md#dữ-liệu-mẫu). Với Android thật cùng mạng, xem [cấu hình kết nối LAN](BE/README.md#demo-desktop-và-android-qua-lan).

## 3. Build và mở hai app

**Desktop**, từ `FE-Admin/`:

```powershell
flutter pub get --enforce-lockfile
flutter build windows --release --no-pub --dart-define=API_BASE_URL=http://127.0.0.1:3000/api/v1
& .\build\windows\x64\runner\Release\blue_moon_admin.exe
```

Bàn giao cả thư mục `build/windows/x64/runner/Release` để giữ `.exe`, DLL và thư mục `data` đi cùng.

**Android emulator x86_64**, từ `FE/`:

```powershell
flutter pub get --enforce-lockfile
flutter build apk --release --no-pub --target-platform android-x64 --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1
adb devices
$emulatorId = Read-Host 'Nhập ID emulator đang chạy, ví dụ emulator-5554'
adb -s $emulatorId install -r .\build\app\outputs\flutter-apk\app-release.apk
adb -s $emulatorId shell am start -n vn.bluemoon.blue_moon_apt/.MainActivity
```

Nếu `adb` chưa có trong `PATH`, dùng `adb.exe` từ thư mục `platform-tools` của Android SDK. Khi app báo lỗi kết nối, mở `http://10.0.2.2:3000/health` trong trình duyệt emulator để kiểm tra kết nối từ AVD về máy Windows. Bản APK này dành cho demo trên emulator x86_64.

## 4. Nghiệm thu

1. **Hóa đơn:** Trên Desktop, nhập chỉ số còn thiếu, xem trước rồi phát hành hóa đơn A101 ở kỳ chưa có hóa đơn. Trên Android, đăng nhập `hung` và tạo yêu cầu trả một phần. Công nợ giữ nguyên lúc `PENDING`. Thử nhập số thu vượt mức trên Desktop, rồi xác nhận khoản hợp lệ bằng mã chứng từ giả. Tải lại Android để đối chiếu số đã thu và dư nợ.
2. **Gửi xe:** Check-in một xe có ô, một xe chưa gán ô, rồi check-out. Đối chiếu số chỗ trống, sơ đồ và lịch sử. Dùng fixture API trên DB test riêng để thử ô tạm ngưng và bãi đầy. Nếu có script của thành viên, trỏ nó vào stack demo riêng và ghi kết quả riêng.
3. **Nhân khẩu:** Với seed bản đồ, `hung` thấy tổng 243 căn, trang chủ hiện tối đa 3 căn. Từ **Xem tất cả 243 căn hộ**, cuộn tới căn cuối và mở đúng chi tiết. Thử `lan` không xem được căn ngoài phạm vi.

Ghi SHA, máy Windows, ID emulator và kết quả từng bước. Giữ ảnh hóa đơn lúc chờ xác nhận và sau khi khoản thu thành công. Để dừng stack và giữ dữ liệu, quay lại terminal ở `BE/` rồi chạy `docker compose @compose down`.

Phạm vi bàn giao hiện tại là Windows native và Android emulator. macOS, Linux và iOS có lượt nghiệm thu riêng. Trước khi triển khai ngoài bản demo local, rà việc đưa token Android từ SharedPreferences sang kho lưu trữ an toàn và theo dõi cảnh báo tương thích của trình kết nối PostgreSQL.
