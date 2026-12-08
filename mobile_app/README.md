# Ứng dụng Di động (Mobile App) — Giám sát Lửa & Khói IoT

Ứng dụng React Native (Expo) kết nối tới máy chủ qua HTTPS. Xem phần bảo mật
và HTTPS trong [README của hệ thống](../README.md#https-trên-raspberry-pi) trước khi chạy.

## Tính năng chính
- **Đăng nhập:** nhập địa chỉ HTTPS, tên tài khoản và mật khẩu. `viewer` chỉ xem;
  `admin` điều khiển và thay đổi cấu hình. Tạo tài khoản bằng `python security.py`.
- **Lưu địa chỉ máy chủ:** chỉ địa chỉ được lưu vào AsyncStorage. Token/mật khẩu
  không lưu trên đĩa; mở lại app cần đăng nhập. Đổi máy chủ sẽ đăng xuất phiên cũ.
- **Xem Camera trực tiếp:** Hỗ trợ cả luồng **MJPEG (`/video_feed`)** và chế độ **Snapshot (`/api/snapshot`)** kèm hiển thị FPS Camera & AI.
- **Cảnh báo Rung khẩn cấp trên điện thoại:** Tự động đổi giao diện báo động Đỏ và **rung điện thoại** khi hệ thống xác nhận có Lửa.
- **Điều khiển từ xa:**
  - Xoay góc camera Servo (`← Trái`, `Giữa (90°)`, `Phải →`).
  - Bật/Tắt chế độ **Phun nước tự động**, bấm **Phun nước** thủ công hoặc **DỪNG BƠM** khẩn cấp.
  - Bấm **Gửi thử cảnh báo Telegram** trực tiếp từ điện thoại.

## Cách chạy nhanh trên điện thoại thật (Không cần build phức tạp)

1. Tạo tài khoản, cấu hình chứng chỉ tin cậy, chạy Caddy và máy chủ trên Pi:
   ```bash
   python serve.py
   ```
2. Tải ứng dụng **Expo Go** trên điện thoại (từ Google Play Store hoặc Apple App Store).
3. Mở Terminal tại thư mục `mobile_app`:
   ```bash
   cd mobile_app
   npm install
   npx expo start
   ```
4. Quét mã QR, nhập địa chỉ HTTPS thực tế và đăng nhập. Chứng chỉ phải hợp lệ và
   được hệ điều hành/app tin cậy; ứng dụng không tắt kiểm tra chứng chỉ. Expo Go
   trên Android có thể không tin CA tự cài: dùng chứng chỉ CA công cộng hoặc bản
   build native cấu hình tin CA phù hợp, như hướng dẫn README hệ thống.

Snapshot được tải bằng bearer header rồi hiển thị trong bộ nhớ. MJPEG native
dùng trang `/camera-view` để thiết lập cookie HttpOnly cùng site cho ảnh;
token không xuất hiện trong URL. Bản web dùng snapshot và cần cấu hình
`CORS_ALLOWED_ORIGINS` chính xác nếu được phục vụ từ origin khác máy chủ.
Đăng xuất hoặc hết hạn phiên dừng hiển thị hình ảnh. Cấu hình ATS/Android
không cho phép HTTP rõ; thay đổi `app.json` cần build lại app native để có hiệu lực.
