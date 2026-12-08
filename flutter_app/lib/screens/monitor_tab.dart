import 'package:flutter/material.dart';

import '../models/monitor_models.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import '../widgets/mjpeg_video_view.dart';

enum VideoInteractionMode { none, aim, corners }

class MonitorTab extends StatefulWidget {
  const MonitorTab({
    super.key,
    required this.serverUrl,
    required this.connected,
    required this.status,
    required this.apiClient,
    required this.busyKey,
    required this.useSnapshotMode,
    required this.onToggleSnapshotMode,
    required this.videoMode,
    required this.onChangeVideoMode,
    required this.draftCorners,
    required this.onVideoTap,
    required this.onRunAction,
    this.aimMarker,
  });

  final String serverUrl;
  final bool connected;
  final MonitorStatus? status;
  final ApiClient apiClient;
  final String? busyKey;
  final bool useSnapshotMode;
  final VoidCallback onToggleSnapshotMode;
  final VideoInteractionMode videoMode;
  final ValueChanged<VideoInteractionMode> onChangeVideoMode;
  final List<List<double>> draftCorners;
  final void Function(double u, double v) onVideoTap;
  final Future<void> Function(
    String key,
    Future<ApiResult> Function() action, {
    bool refreshAfter,
  }) onRunAction;
  final List<double>? aimMarker;

  @override
  State<MonitorTab> createState() => _MonitorTabState();
}

class _MonitorTabState extends State<MonitorTab> {
  bool _showOverlay = false;

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => _FullscreenCameraPage(
          serverUrl: widget.serverUrl,
          connected: widget.connected,
          status: widget.status,
          apiClient: widget.apiClient,
          useSnapshotMode: widget.useSnapshotMode,
          onRunAction: widget.onRunAction,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final isRunning = widget.connected && (status?.isRunning ?? false);
    final servo = status?.servo;
    final pump = status?.pump;
    final nozzle = status?.nozzle;
    final autoArmed = status?.autoArmed ?? false;
    final busy = widget.busyKey != null;

    final panAngle = servo?.pan?.angle ?? servo?.angle;
    final tiltAngle = servo?.tilt?.angle;

    final savedCorners = nozzle?.calibration?.corners ?? const <List<double>>[];
    final activeCorners = widget.videoMode == VideoInteractionMode.corners
        ? widget.draftCorners
        : savedCorners;
    final showPolygon = widget.videoMode == VideoInteractionMode.corners ||
        (_showOverlay && savedCorners.isNotEmpty);

    String? interactiveHint;
    if (widget.videoMode == VideoInteractionMode.aim) {
      interactiveHint = 'Chạm vào vùng sàn trên video để ngắm vòi nước';
    } else if (widget.videoMode == VideoInteractionMode.corners) {
      const steps = ['1: Gốc (0,0)', '2: Đầu cạnh X', '3: Góc đối diện', '4: Đầu cạnh Y'];
      final idx = widget.draftCorners.length;
      interactiveHint = idx < 4
          ? 'Chọn góc ${steps[idx]} ($idx/4)'
          : 'Đã chọn đủ 4 góc — vào tab Hiệu chuẩn để lưu';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Live Camera Card
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardHeader(
                title: 'Camera trực tiếp',
                trailing: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isRunning)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.red.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, size: 7, color: AppColors.red),
                            SizedBox(width: 4),
                            Text(
                              'LIVE',
                              style: TextStyle(
                                color: AppColors.red,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    _HeaderChipButton(
                      label: widget.useSnapshotMode ? 'Snapshot' : 'MJPEG',
                      onTap: widget.onToggleSnapshotMode,
                    ),
                    _HeaderChipButton(
                      icon: Icons.fullscreen_rounded,
                      label: 'Toàn MH',
                      onTap: _openFullscreen,
                    ),
                  ],
                ),
              ),
              AspectRatio(
                aspectRatio: status?.frameAspect ?? (4 / 3),
                child: LiveCameraView(
                  serverUrl: widget.serverUrl,
                  isRunning: isRunning,
                  connected: widget.connected,
                  useSnapshotMode: widget.useSnapshotMode,
                  apiClient: widget.apiClient,
                  frameSize: status?.frameSize,
                  overlayCorners: activeCorners,
                  showCornerOverlay: showPolygon,
                  aimMarker: widget.aimMarker,
                  interactiveHint: interactiveHint,
                  onNormalizedTap: widget.videoMode == VideoInteractionMode.none
                      ? null
                      : widget.onVideoTap,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: 'Camera FPS',
                            value: status != null
                                ? status.cameraFps.toStringAsFixed(1)
                                : '--',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricTile(
                            label: 'AI FPS',
                            value: status != null
                                ? status.aiFps.toStringAsFixed(1)
                                : '--',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _MetricTile(
                            label: 'Góc Pan / Tilt',
                            value: panAngle == null
                                ? '--°'
                                : tiltAngle == null
                                    ? '${panAngle.round()}°'
                                    : '${panAngle.round()}°/${tiltAngle.round()}°',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _ActionButton(
                            label: widget.videoMode == VideoInteractionMode.aim
                                ? 'Tắt chạm để ngắm'
                                : 'Chạm video để ngắm',
                            icon: Icons.gps_fixed_rounded,
                            active: widget.videoMode == VideoInteractionMode.aim,
                            onTap: !isRunning
                                ? null
                                : () => widget.onChangeVideoMode(
                                      widget.videoMode == VideoInteractionMode.aim
                                          ? VideoInteractionMode.none
                                          : VideoInteractionMode.aim,
                                    ),
                          ),
                        ),
                        if (savedCorners.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _ActionButton(
                            label: _showOverlay ? 'Ẩn vùng sàn' : 'Hiện vùng sàn',
                            icon: Icons.crop_free_rounded,
                            active: _showOverlay,
                            onTap: () => setState(() => _showOverlay = !_showOverlay),
                          ),
                        ],
                      ],
                    ),
                    if (status?.cameraSource == 'csi') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _ActionButton(
                              label: 'Lấy nét AF',
                              onTap: busy
                                  ? null
                                  : () => widget.onRunAction(
                                        'cam-af',
                                        () => widget.apiClient.cameraAction('autofocus'),
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _ActionButton(
                              label: 'Nét gần',
                              onTap: busy
                                  ? null
                                  : () => widget.onRunAction(
                                        'cam-near',
                                        () => widget.apiClient.cameraAction('focus_near'),
                                      ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _ActionButton(
                              label: 'Nét xa',
                              onTap: busy
                                  ? null
                                  : () => widget.onRunAction(
                                        'cam-far',
                                        () => widget.apiClient.cameraAction('focus_far'),
                                      ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Two-Axis Nozzle & Servo Control
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardHeader(
                title: 'Vòi nước hai trục (Servo SG90)',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x14FFFFFF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    panAngle == null
                        ? '--°'
                        : tiltAngle == null
                            ? 'Pan ${panAngle.round()}°'
                            : 'Ngang ${panAngle.round()}° · Dọc ${tiltAngle.round()}°',
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _ActionButton(
                            label: '← Trái',
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'servo-left',
                                      () => widget.apiClient.servoAction('left'),
                                    ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ActionButton(
                            label: 'Giữa',
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'servo-center',
                                      () => widget.apiClient.servoAction('center'),
                                    ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ActionButton(
                            label: 'Phải →',
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'servo-right',
                                      () => widget.apiClient.servoAction('right'),
                                    ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _ActionButton(
                            label: '↑ Lên',
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'servo-up',
                                      () => widget.apiClient.servoAction('up'),
                                    ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ActionButton(
                            label: '↓ Xuống',
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'servo-down',
                                      () => widget.apiClient.servoAction('down'),
                                    ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Chọn nhanh góc Pan:',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [30, 60, 90, 120, 150].map((deg) {
                        final selected =
                            panAngle != null && panAngle.round() == deg;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: busy
                                  ? null
                                  : () => widget.onRunAction(
                                        'servo-$deg',
                                        () => widget.apiClient.servoAction(
                                          'set',
                                          angle: deg.toDouble(),
                                        ),
                                      ),
                              child: Container(
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.accent
                                      : const Color(0x0DFFFFFF),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.accent
                                        : AppColors.border,
                                  ),
                                ),
                                child: Text(
                                  '$deg°',
                                  style: TextStyle(
                                    color: selected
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
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0x08FFFFFF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Ngắm khô — khóa bơm',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  nozzle == null
                                      ? 'Đang nạp thông tin vòi...'
                                      : '${nozzle.dryRun ? "NGẮM KHÔ" : "CÓ NƯỚC"} · ${nozzle.calibrated ? "Đã hiệu chuẩn" : "Chưa hiệu chuẩn"}\n${nozzle.message}',
                                  style: const TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: nozzle?.dryRun ?? true,
                            activeTrackColor: AppColors.amber,
                            onChanged: busy
                                ? null
                                : (val) => widget.onRunAction(
                                      'nozzle-dry-run',
                                      () => widget.apiClient.nozzleDryRun(val),
                                    ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 3. Water Pump Control
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CardHeader(
                title: 'Hệ thống Bơm Chữa Cháy',
                trailing: Text(
                  (pump?.isOn ?? false)
                      ? '● ĐANG PHUN'
                      : autoArmed
                          ? '● AUTO BẬT'
                          : '● TẮT',
                  style: TextStyle(
                    color: (pump?.isOn ?? false)
                        ? AppColors.red
                        : autoArmed
                            ? AppColors.green
                            : AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ActionButton(
                      label: autoArmed
                          ? '✓ Đang BẬT phun tự động khi có lửa'
                          : 'Bật phun tự động khi có lửa',
                      icon: autoArmed ? Icons.shield_rounded : Icons.shield_outlined,
                      activeGreen: autoArmed,
                      onTap: busy
                          ? null
                          : () => widget.onRunAction(
                                'pump-arm',
                                () => widget.apiClient.setAutoArm(!autoArmed),
                              ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _ActionButton(
                            label: 'Phun nước ngay',
                            icon: Icons.water_drop_rounded,
                            primary: true,
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'pump-on',
                                      () => widget.apiClient.pumpAction('on'),
                                    ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ActionButton(
                            label: 'DỪNG BƠM',
                            icon: Icons.stop_circle_rounded,
                            danger: true,
                            onTap: busy
                                ? null
                                : () => widget.onRunAction(
                                      'pump-stop',
                                      () => widget.apiClient.pumpAction('stop'),
                                    ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _pumpStatusText(pump, autoArmed),
                      style: TextStyle(
                        color: (pump?.isOn ?? false)
                            ? AppColors.red
                            : autoArmed
                                ? AppColors.green
                                : AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 4. Quick Telegram & System Actions
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ActionButton(
                  label: widget.busyKey == 'telegram-test'
                      ? 'Đang gửi thử Telegram...'
                      : (status?.telegram.configured ?? false)
                          ? 'Gửi thử ảnh & cảnh báo Telegram'
                          : 'Test Telegram (Chưa có Token/Chat ID)',
                  icon: Icons.send_rounded,
                  onTap: busy
                      ? null
                      : () => widget.onRunAction(
                            'telegram-test',
                            () => widget.apiClient.testTelegram(),
                          ),
                ),
                if (status != null && (status.isError || status.isStopped)) ...[
                  const SizedBox(height: 8),
                  _ActionButton(
                    label: 'Khởi động lại hệ thống',
                    icon: Icons.restart_alt_rounded,
                    danger: true,
                    onTap: busy
                        ? null
                        : () => widget.onRunAction(
                              'restart',
                              () => widget.apiClient.restartSystem(),
                            ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _pumpStatusText(PumpState? pump, bool autoArmed) {
    if (pump == null) return 'Bơm: chưa có dữ liệu.';
    if (pump.isOn) {
      return 'Đang phun nước: còn ${pump.secondsRemaining.toStringAsFixed(1)}s';
    }
    if (autoArmed) {
      final cd = pump.cooldownRemaining;
      final cdText = cd > 0 ? ' · chờ ${cd.ceil()}s' : '';
      return 'Tự động phun đã bật (${pump.runsLastMinute}/${pump.maxPerMinute} lần/phút)$cdText';
    }
    return 'Bơm: đang tắt.';
  }
}

class _FullscreenCameraPage extends StatelessWidget {
  const _FullscreenCameraPage({
    required this.serverUrl,
    required this.connected,
    required this.status,
    required this.apiClient,
    required this.useSnapshotMode,
    required this.onRunAction,
  });

  final String serverUrl;
  final bool connected;
  final MonitorStatus? status;
  final ApiClient apiClient;
  final bool useSnapshotMode;
  final Future<void> Function(
    String key,
    Future<ApiResult> Function() action, {
    bool refreshAfter,
  }) onRunAction;

  @override
  Widget build(BuildContext context) {
    final isRunning = connected && (status?.isRunning ?? false);
    final panAngle = status?.servo.pan?.angle ?? status?.servo.angle;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        title: Text(
          'Camera Toàn Màn Hình (${panAngle == null ? "--°" : "${panAngle.round()}°"})',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LiveCameraView(
                serverUrl: serverUrl,
                isRunning: isRunning,
                connected: connected,
                useSnapshotMode: useSnapshotMode,
                apiClient: apiClient,
                frameSize: status?.frameSize,
              ),
            ),
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: _ActionButton(
                      label: '← Trái',
                      onTap: () => onRunAction(
                        'fs-left',
                        () => apiClient.servoAction('left'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionButton(
                      label: 'Giữa',
                      onTap: () => onRunAction(
                        'fs-center',
                        () => apiClient.servoAction('center'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionButton(
                      label: 'Phải →',
                      onTap: () => onRunAction(
                        'fs-right',
                        () => apiClient.servoAction('right'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionButton(
                      label: 'Phun',
                      primary: true,
                      onTap: () => onRunAction(
                        'fs-pump',
                        () => apiClient.pumpAction('on'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _ActionButton(
                      label: 'Dừng',
                      danger: true,
                      onTap: () => onRunAction(
                        'fs-stop',
                        () => apiClient.pumpAction('stop'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x0FFFFFFF))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _HeaderChipButton extends StatelessWidget {
  const _HeaderChipButton({
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: AppColors.textSoft),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textSoft,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.active = false,
    this.activeGreen = false,
    this.primary = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool active;
  final bool activeGreen;
  final bool primary;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    Color bg = const Color(0x0DFFFFFF);
    Color border = const Color(0x26FFFFFF);
    Color fg = AppColors.textPrimary;

    if (activeGreen) {
      bg = AppColors.green;
      border = AppColors.green;
      fg = const Color(0xFF07120D);
    } else if (active) {
      bg = AppColors.accent.withValues(alpha: 0.22);
      border = AppColors.accent;
      fg = AppColors.accent;
    } else if (primary) {
      bg = AppColors.accent.withValues(alpha: 0.16);
      border = AppColors.accent.withValues(alpha: 0.5);
      fg = const Color(0xFF9EC5FF);
    } else if (danger) {
      bg = AppColors.red.withValues(alpha: 0.16);
      border = AppColors.red.withValues(alpha: 0.5);
      fg = const Color(0xFFFF9E9E);
    }

    return Opacity(
      opacity: onTap == null ? 0.5 : 1.0,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
