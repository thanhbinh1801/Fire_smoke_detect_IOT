# Fire & Smoke IoT Mobile App (Flutter)

Ứng dụng di động **Flutter** hỗ trợ Android, iOS và Windows, kết nối trực tiếp qua mạng Wi-Fi/LAN tới máy chủ `web_server.py` trên Raspberry Pi 4 hoặc Laptop.

## Tính năng chính

- **Giám sát Camera trực tiếp (`MJPEG` & `Snapshot`):**
  - Đọc luồng `/video_feed` (MJPEG multipart) trực tiếp bằng Dart hoặc chuyển sang chế độ `/api/snapshot`.
  - Hỗ trợ xem toàn màn hình kèm nút điều khiển nhanh Servo & Bơm.
  - Hiển thị trạng thái cảnh báo lửa thời gian thực, Camera FPS, AI FPS, góc Pan/Tilt hiện tại và rung phản hồi khi phát hiện lửa.
- **Điều khiển Vòi nước 2 trục (Pan/Tilt) & Bơm chữa cháy:**
  - Điều khiển tay (`← Trái`, `Giữa`, `Phải →`, `↑ Lên`, `↓ Xuống`) và các mốc góc Pan nhanh (`30°–150°`).
  - Hỗ trợ **Chạm video để ngắm** (`POST /api/nozzle` với tọa độ chuẩn hóa `(u, v)` có bù lề `BoxFit.contain`).
  - Bật/tắt chế độ **Ngắm khô — khóa bơm** (`dry_run`), **Phun tự động khi có lửa** (`arm/disarm`), **Phun nước ngay** và **DỪNG BƠM** khẩn cấp.
  - Tự động hiện nút lấy nét (AF / Nét gần / Nét xa) khi máy chủ dùng camera CSI.
- **Hiệu chuẩn sàn & cơ cấu vòi (`Hiệu chuẩn`):**
  - Chọn 4 góc sàn trực tiếp trên khung hình video (`(0,0) → cạnh X → góc đối diện → cạnh Y`) kèm lớp phủ đa giác trực quan.
  - Chỉnh đầy đủ thông số kích thước sàn, tọa độ vòi/camera, kiểu cơ cấu (`yaw_pitch` / `tilt_xy`), chiều quay ±1 và mẫu bù nước JSON (`water_samples`).
  - Ngắm thử theo tọa độ sàn `(x, y)` (cm).
- **Nhật ký & Cài đặt AI (`Nhật ký`, `Cài đặt`):**
  - Xem và xóa lịch sử cảnh báo lửa.
  - Lưu địa chỉ IP máy chủ bằng `SharedPreferences`.
  - Tinh chỉnh ngưỡng lửa/khói, `ROI Zoom`, bộ lọc tiền xử lý (`CLAHE`, `Auto WB`, `Sharpen`, `Gamma`) theo phiên chạy hiện tại và gửi thử cảnh báo Telegram.

## Cách chạy

1. Khởi động máy chủ backend trên Raspberry Pi hoặc Laptop:
   ```bash
   python web_server.py
   ```
2. Chạy ứng dụng Flutter:
   ```bash
   cd flutter_app
   flutter pub get
   flutter run
   ```
3. Build APK Android (tùy chọn):
   ```bash
   cd flutter_app
   flutter build apk --release
   ```
4. Trong tab **Cài đặt**, nhập địa chỉ IP của máy đang chạy `web_server.py` (ví dụ `http://192.168.1.50:5000`) và bấm **Lưu IP**.
