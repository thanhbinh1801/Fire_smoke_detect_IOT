import 'package:flutter/material.dart';

import '../models/monitor_models.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({
    super.key,
    required this.serverUrl,
    required this.status,
    required this.apiClient,
    required this.busyKey,
    required this.vibrateEnabled,
    required this.onToggleVibrate,
    required this.onSaveServerUrl,
    required this.onRunAction,
  });

  final String serverUrl;
  final MonitorStatus? status;
  final ApiClient apiClient;
  final String? busyKey;
  final bool vibrateEnabled;
  final ValueChanged<bool> onToggleVibrate;
  final Future<void> Function(String rawUrl) onSaveServerUrl;
  final Future<void> Function(
    String key,
    Future<ApiResult> Function() action, {
    bool refreshAfter,
  }) onRunAction;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  late TextEditingController _urlCtrl;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.serverUrl);
  }

  @override
  void didUpdateWidget(covariant SettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverUrl != widget.serverUrl &&
        _urlCtrl.text.trim() != widget.serverUrl) {
      _urlCtrl.text = widget.serverUrl;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  void _adjustThreshold(String key, double current, double delta) {
    final next = (current + delta).clamp(0.10, 0.95);
    final rounded = double.parse(next.toStringAsFixed(2));
    widget.onRunAction(
      key,
      () => widget.apiClient.updateSettings({key: rounded}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.status?.settings;
    final busy = widget.busyKey != null;

    final fireThresh = settings?.fireConfidenceThreshold ?? 0.35;
    final smokeThresh = settings?.smokeConfidenceThreshold ?? 0.35;
    final roiZoom = settings?.roiZoomEnabled ?? true;
    final clahe = settings?.enableClahe ?? false;
    final autoWb = settings?.autoWb ?? false;
    final sharpen = settings?.sharpen ?? false;
    final gamma = settings?.gamma ?? 1.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Server Connection & Alerts
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Kết nối Thiết bị & Cảnh báo',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Địa chỉ IP & Cổng của Raspberry Pi / Laptop:',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _urlCtrl,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          hintText: defaultServerUrl,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: const Color(0xFF07101E),
                        minimumSize: const Size(86, 42),
                      ),
                      onPressed: () => widget.onSaveServerUrl(_urlCtrl.text),
                      child: const Text(
                        'Lưu IP',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Rung điện thoại khi phát hiện lửa',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Phản hồi xúc giác liên tục khi trạng thái khẩn cấp kích hoạt',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  value: widget.vibrateEnabled,
                  activeTrackColor: AppColors.red,
                  onChanged: widget.onToggleVibrate,
                ),
                const Divider(),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size.fromHeight(42),
                  ),
                  onPressed: busy
                      ? null
                      : () => widget.onRunAction(
                            'telegram-test',
                            () => widget.apiClient.testTelegram(),
                          ),
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: Text(
                    widget.busyKey == 'telegram-test'
                        ? 'Đang gửi tới Telegram...'
                        : 'Gửi thử ảnh & cảnh báo về Telegram Bot',
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 2. Real-time AI Thresholds
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Tinh chỉnh Ngưỡng AI (Thời gian thực)',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Chỉ có hiệu lực trong phiên chạy hiện tại và mất khi khởi động lại. Không thay đổi giới hạn an toàn bơm/servo.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                _StepperRow(
                  title: 'Ngưỡng nhận diện LỬA',
                  subtitle: 'Thấp hơn = nhạy lửa nhỏ · Cao hơn = giảm báo giả',
                  valueText: '${(fireThresh * 100).round()}%',
                  onMinus: busy
                      ? null
                      : () => _adjustThreshold(
                            'fire_confidence_threshold',
                            fireThresh,
                            -0.05,
                          ),
                  onPlus: busy
                      ? null
                      : () => _adjustThreshold(
                            'fire_confidence_threshold',
                            fireThresh,
                            0.05,
                          ),
                ),
                const Divider(),
                _StepperRow(
                  title: 'Ngưỡng nhận diện KHÓI',
                  subtitle: 'Ngưỡng cấu hình backend (detector hiện chỉ lọc lửa)',
                  valueText: '${(smokeThresh * 100).round()}%',
                  onMinus: busy
                      ? null
                      : () => _adjustThreshold(
                            'smoke_confidence_threshold',
                            smokeThresh,
                            -0.05,
                          ),
                  onPlus: busy
                      ? null
                      : () => _adjustThreshold(
                            'smoke_confidence_threshold',
                            smokeThresh,
                            0.05,
                          ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'ROI Zoom 2 giai đoạn (Lửa ở xa)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Tự động cắt 1:1 vùng nghi ngờ 320×320 để phát hiện đốm lửa nhỏ',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  value: roiZoom,
                  activeTrackColor: AppColors.green,
                  onChanged: busy
                      ? null
                      : (val) => widget.onRunAction(
                            'roi_zoom_enabled',
                            () => widget.apiClient.updateSettings({'roi_zoom_enabled': val}),
                          ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 3. Preprocessing Filters
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Bộ lọc Tiền xử lý ảnh (Preprocessing)',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tăng tương phản CLAHE (LAB)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Cải thiện vùng tối hoặc ngược sáng',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  value: clahe,
                  activeTrackColor: AppColors.green,
                  onChanged: busy
                      ? null
                      : (val) => widget.onRunAction(
                            'enable_clahe',
                            () => widget.apiClient.updateSettings({'enable_clahe': val}),
                          ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Cân bằng trắng tự động (Gray-World)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Ổn định màu lửa dưới ánh đèn vàng/huỳnh quang',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  value: autoWb,
                  activeTrackColor: AppColors.green,
                  onChanged: busy
                      ? null
                      : (val) => widget.onRunAction(
                            'auto_wb',
                            () => widget.apiClient.updateSettings({'auto_wb': val}),
                          ),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Làm sắc nét biên (Sharpen)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Tăng độ nét viền ngọn lửa ở khoảng cách xa',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                  ),
                  value: sharpen,
                  activeTrackColor: AppColors.green,
                  onChanged: busy
                      ? null
                      : (val) => widget.onRunAction(
                            'sharpen',
                            () => widget.apiClient.updateSettings({'sharpen': val}),
                          ),
                ),
                const Divider(),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      const TextSpan(text: 'Hiệu chỉnh sáng Gamma: '),
                      TextSpan(
                        text: gamma.toStringAsFixed(2),
                        style: const TextStyle(color: AppColors.accent),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  '< 1.0: Giảm lóa sáng · 1.0: Mặc định · > 1.0: Làm sáng vùng tối',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [0.7, 0.85, 1.0, 1.2, 1.5].map((g) {
                    final active = (gamma - g).abs() < 0.03;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: busy
                              ? null
                              : () => widget.onRunAction(
                                    'gamma',
                                    () => widget.apiClient.updateSettings({'gamma': g}),
                                  ),
                          child: Container(
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active
                                  ? AppColors.accent
                                  : const Color(0x0DFFFFFF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active ? AppColors.accent : AppColors.border,
                              ),
                            ),
                            child: Text(
                              g.toString(),
                              style: TextStyle(
                                color: active
                                    ? const Color(0xFF07101E)
                                    : AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.title,
    required this.subtitle,
    required this.valueText,
    required this.onMinus,
    required this.onPlus,
  });

  final String title;
  final String subtitle;
  final String valueText;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            children: [
              _RoundStepButton(label: '-', onTap: onMinus),
              SizedBox(
                width: 48,
                child: Text(
                  valueText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _RoundStepButton(label: '+', onTap: onPlus),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoundStepButton extends StatelessWidget {
  const _RoundStepButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
