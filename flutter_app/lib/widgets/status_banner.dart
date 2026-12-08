import 'package:flutter/material.dart';

import '../models/monitor_models.dart';
import '../theme/app_theme.dart';

class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.connected,
    required this.serverUrl,
    required this.status,
  });

  final bool connected;
  final String serverUrl;
  final MonitorStatus? status;

  @override
  Widget build(BuildContext context) {
    Color accentColor;
    Color bgColor;
    Color borderColor;
    IconData icon;
    String title;
    String subtitle;

    if (!connected || status == null) {
      accentColor = AppColors.textMuted;
      bgColor = const Color(0xFF1A2230);
      borderColor = AppColors.border;
      icon = Icons.cloud_off_rounded;
      title = 'MẤT KẾT NỐI THIẾT BỊ';
      subtitle = 'Kiểm tra địa chỉ IP ($serverUrl) trong tab Cài đặt.';
    } else if (status!.fireDetected) {
      accentColor = AppColors.red;
      bgColor = const Color(0x2E5C1B1B);
      borderColor = const Color(0x88FF5C5C);
      icon = Icons.local_fire_department_rounded;
      title = 'CẢNH BÁO KHẨN: PHÁT HIỆN LỬA!';
      subtitle = 'Đã kích hoạt còi, đèn LED và cảnh báo.';
    } else if (status!.isError) {
      accentColor = AppColors.red;
      bgColor = const Color(0x2E5C1B1B);
      borderColor = const Color(0x88FF5C5C);
      icon = Icons.warning_amber_rounded;
      title = 'LỖI HỆ THỐNG';
      subtitle = status!.error ?? 'Kiểm tra kết nối camera hoặc model ONNX.';
    } else if (status!.detections.isNotEmpty) {
      accentColor = AppColors.amber;
      bgColor = const Color(0x244B3412);
      borderColor = const Color(0x88FFB84D);
      icon = Icons.visibility_rounded;
      title = 'ĐANG THEO DÕI MỤC TIÊU';
      subtitle = 'Phát hiện tín hiệu nghi ngờ, đang chờ xác nhận ổn định.';
    } else if (status!.isRunning) {
      accentColor = AppColors.green;
      bgColor = const Color(0x1E163A2A);
      borderColor = const Color(0x553DDC97);
      icon = Icons.verified_user_rounded;
      title = 'HỆ THỐNG AN TOÀN';
      subtitle = 'Không phát hiện lửa trong khung hình.';
    } else {
      accentColor = AppColors.amber;
      bgColor = const Color(0x244B3412);
      borderColor = const Color(0x66FFB84D);
      icon = Icons.hourglass_top_rounded;
      title = status!.status == 'stopped' ? 'ĐÃ TẠM DỪNG' : 'ĐANG KHỞI ĐỘNG';
      subtitle = status!.status == 'stopped'
          ? 'Hệ thống đang tạm dừng.'
          : 'Đang kết nối camera và nạp model AI...';
    }

    final detCount = status?.detections.length ?? 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accentColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textSoft,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (detCount > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: accentColor.withValues(alpha: 0.5)),
              ),
              child: Text(
                '$detCount mục tiêu',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
