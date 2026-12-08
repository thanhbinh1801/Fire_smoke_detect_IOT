import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/monitor_models.dart';
import '../services/api_client.dart';
import '../theme/app_theme.dart';
import '../widgets/mjpeg_video_view.dart';
import 'monitor_tab.dart';

class CalibrationTab extends StatefulWidget {
  const CalibrationTab({
    super.key,
    required this.serverUrl,
    required this.connected,
    required this.status,
    required this.apiClient,
    required this.busyKey,
    required this.useSnapshotMode,
    required this.videoMode,
    required this.draftCorners,
    required this.onStartCornerPick,
    required this.onUndoCorner,
    required this.onCancelCornerPick,
    required this.onVideoTap,
    required this.onSaveCalibration,
    required this.onAimFloor,
  });

  final String serverUrl;
  final bool connected;
  final MonitorStatus? status;
  final ApiClient apiClient;
  final String? busyKey;
  final bool useSnapshotMode;
  final VideoInteractionMode videoMode;
  final List<List<double>> draftCorners;
  final Future<void> Function() onStartCornerPick;
  final VoidCallback onUndoCorner;
  final VoidCallback onCancelCornerPick;
  final void Function(double u, double v) onVideoTap;
  final Future<bool> Function(NozzleCalibration cal, {required bool settingsOnly})
      onSaveCalibration;
  final Future<void> Function(double x, double y) onAimFloor;

  @override
  State<CalibrationTab> createState() => _CalibrationTabState();
}

class _CalibrationTabState extends State<CalibrationTab> {
  final _controllers = <String, TextEditingController>{};
  final _samplesCtrl = TextEditingController(text: '[]');
  final _aimXCtrl = TextEditingController(text: '14');
  final _aimYCtrl = TextEditingController(text: '9');

  NozzleCalibration? _loadedBaseline;
  String _mechanism = 'yaw_pitch';
  int _panSign = 1;
  int _tiltSign = 1;
  String? _localError;

  static const _numericFields = <MapEntry<String, String>>[
    MapEntry('length_cm', 'Dài sàn (cm)'),
    MapEntry('width_cm', 'Rộng sàn (cm)'),
    MapEntry('nozzle_x_cm', 'Vòi X (cm)'),
    MapEntry('nozzle_y_cm', 'Vòi Y (cm)'),
    MapEntry('nozzle_height_cm', 'Cao đầu vòi (cm)'),
    MapEntry('camera_height_cm', 'Cao camera (cm)'),
    MapEntry('camera_x_cm', 'Camera X (cm)'),
    MapEntry('camera_y_cm', 'Camera Y (cm)'),
    MapEntry('target_height_cm', 'Cao mục tiêu (cm)'),
    MapEntry('rotation_deg', 'Hướng lắp trục (°)'),
    MapEntry('anchor_y', 'Điểm ngắm box (0–1)'),
  ];

  @override
  void initState() {
    super.initState();
    for (final entry in _numericFields) {
      _controllers[entry.key] = TextEditingController();
    }
    _syncFromStatusIfUnloaded();
  }

  @override
  void didUpdateWidget(covariant CalibrationTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromStatusIfUnloaded();
  }

  void _syncFromStatusIfUnloaded({bool force = false}) {
    final cal = widget.status?.nozzle?.calibration;
    if (cal == null) return;
    if (!force && _loadedBaseline != null) return;
    _applyCalibrationToForm(cal);
  }

  void _applyCalibrationToForm(NozzleCalibration cal) {
    _loadedBaseline = cal;
    _controllers['length_cm']!.text = _fmt(cal.lengthCm);
    _controllers['width_cm']!.text = _fmt(cal.widthCm);
    _controllers['nozzle_x_cm']!.text = _fmt(cal.nozzleXCm);
    _controllers['nozzle_y_cm']!.text = _fmt(cal.nozzleYCm);
    _controllers['nozzle_height_cm']!.text = _fmt(cal.nozzleHeightCm);
    _controllers['camera_height_cm']!.text = _fmt(cal.cameraHeightCm);
    _controllers['camera_x_cm']!.text = _fmt(cal.cameraXCm);
    _controllers['camera_y_cm']!.text = _fmt(cal.cameraYCm);
    _controllers['target_height_cm']!.text = _fmt(cal.targetHeightCm);
    _controllers['rotation_deg']!.text = _fmt(cal.rotationDeg);
    _controllers['anchor_y']!.text = _fmt(cal.anchorY);
    _mechanism = cal.mechanism;
    _panSign = cal.panSign;
    _tiltSign = cal.tiltSign;
    _samplesCtrl.text = cal.waterSamplesPrettyJson();
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _samplesCtrl.dispose();
    _aimXCtrl.dispose();
    _aimYCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool settingsOnly}) async {
    setState(() => _localError = null);

    final baseline = _loadedBaseline ?? widget.status?.nozzle?.calibration;
    if (baseline == null) {
      setState(() => _localError = 'Chưa nạp được thông số từ máy chủ.');
      return;
    }

    double parseField(String key) {
      final raw = _controllers[key]!.text.trim();
      final val = double.tryParse(raw);
      if (val == null || !val.isFinite) {
        throw FormatException('Vui lòng nhập số hợp lệ cho "$key".');
      }
      return val;
    }

    try {
      final rawSamples = jsonDecode(_samplesCtrl.text.trim().isEmpty
          ? '[]'
          : _samplesCtrl.text.trim());
      if (rawSamples is! List) {
        throw const FormatException('Mẫu bù nước phải là mảng JSON.');
      }
      final parsedSamples = <Map<String, double>>[];
      for (final item in rawSamples) {
        if (item is! Map) {
          throw const FormatException('Mỗi mẫu bù nước phải là đối tượng JSON.');
        }
        parsedSamples.add({
          'x': (item['x'] as num).toDouble(),
          'y': (item['y'] as num).toDouble(),
          'dx': (item['dx'] as num).toDouble(),
          'dy': (item['dy'] as num).toDouble(),
        });
      }

      List<List<double>> corners = baseline.corners;
      double imageAspect = baseline.imageAspect;

      if (!settingsOnly) {
        final frameSize = widget.status?.frameSize;
        if (frameSize == null || frameSize.length < 2 || frameSize[1] <= 0) {
          throw const FormatException('Chưa có khung hình camera.');
        }
        if (widget.draftCorners.length != 4) {
          throw FormatException(
            'Đã chọn ${widget.draftCorners.length}/4 góc. Cần chọn đủ 4 góc trước khi lưu.',
          );
        }
        corners = widget.draftCorners;
        imageAspect = frameSize[0] / frameSize[1];
      }

      final next = NozzleCalibration(
        lengthCm: parseField('length_cm'),
        widthCm: parseField('width_cm'),
        nozzleXCm: parseField('nozzle_x_cm'),
        nozzleYCm: parseField('nozzle_y_cm'),
        nozzleHeightCm: parseField('nozzle_height_cm'),
        cameraXCm: parseField('camera_x_cm'),
        cameraYCm: parseField('camera_y_cm'),
        cameraHeightCm: parseField('camera_height_cm'),
        targetHeightCm: parseField('target_height_cm'),
        corners: corners,
        imageAspect: imageAspect,
        mechanism: _mechanism,
        panSign: _panSign,
        tiltSign: _tiltSign,
        rotationDeg: parseField('rotation_deg'),
        anchorY: parseField('anchor_y'),
        waterSamples: parsedSamples,
      );

      final ok = await widget.onSaveCalibration(next, settingsOnly: settingsOnly);
      if (ok && mounted) {
        setState(() {
          _loadedBaseline = next;
        });
      }
    } catch (e) {
      setState(() => _localError = e is FormatException ? e.message : e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final nozzle = status?.nozzle;
    final isRunning = widget.connected && (status?.isRunning ?? false);
    final busy = widget.busyKey != null;
    final pickingCorners = widget.videoMode == VideoInteractionMode.corners;
    final activeCorners = pickingCorners
        ? widget.draftCorners
        : (nozzle?.calibration?.corners ?? const <List<double>>[]);

    const cornerSteps = [
      '1: Gốc (0,0)',
      '2: Đầu cạnh X',
      '3: Góc đối diện',
      '4: Đầu cạnh Y',
    ];
    final hint = pickingCorners
        ? (widget.draftCorners.length < 4
            ? 'Chạm vào góc ${cornerSteps[widget.draftCorners.length]} (${widget.draftCorners.length}/4)'
            : 'Đã đủ 4 góc! Bấm "Lưu 4 góc và hiệu chuẩn" bên dưới.')
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Interactive 4-Corner Floor Calibration Card
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Hiệu chuẩn 4 góc sàn',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (nozzle?.calibrated ?? false)
                            ? AppColors.green.withValues(alpha: 0.16)
                            : AppColors.amber.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        (nozzle?.calibrated ?? false)
                            ? 'Đã hiệu chuẩn'
                            : 'Chưa hiệu chuẩn',
                        style: TextStyle(
                          color: (nozzle?.calibrated ?? false)
                              ? AppColors.green
                              : AppColors.amber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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
                  showCornerOverlay: true,
                  interactiveHint: hint,
                  onNormalizedTap: pickingCorners ? widget.onVideoTap : null,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Thứ tự chọn: gốc (0,0) → đầu cạnh X → góc đối diện → đầu cạnh Y. Bắt đầu chọn góc sẽ tự dừng bơm và disarm.',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: pickingCorners
                                ? AppColors.amber
                                : AppColors.accent,
                            foregroundColor: const Color(0xFF07101E),
                          ),
                          onPressed: busy ? null : widget.onStartCornerPick,
                          icon: const Icon(Icons.crop_free_rounded, size: 17),
                          label: Text(
                            pickingCorners ? 'Chọn lại từ đầu (0/4)' : 'Chọn lại 4 góc',
                          ),
                        ),
                        if (pickingCorners && widget.draftCorners.isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: widget.onUndoCorner,
                            icon: const Icon(Icons.undo_rounded, size: 17),
                            label: const Text('Hoàn tác'),
                          ),
                        if (pickingCorners)
                          OutlinedButton(
                            onPressed: widget.onCancelCornerPick,
                            child: const Text('Hủy chọn'),
                          ),
                      ],
                    ),
                    if (widget.draftCorners.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Góc đã chọn (${widget.draftCorners.length}/4): '
                        '${widget.draftCorners.map((p) => "(${p[0].toStringAsFixed(3)}, ${p[1].toStringAsFixed(3)})").join(" | ")}',
                        style: const TextStyle(color: AppColors.textSoft, fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // 2. Test Aim by Floor Coordinates (cm)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ngắm thử theo tọa độ sàn (cm)',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _aimXCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(labelText: 'X (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _aimYCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(labelText: 'Y (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.surfaceElevated,
                        foregroundColor: AppColors.accent,
                        side: const BorderSide(color: AppColors.accent),
                        minimumSize: const Size(82, 42),
                      ),
                      onPressed: busy
                          ? null
                          : () {
                              final x = double.tryParse(_aimXCtrl.text.trim());
                              final y = double.tryParse(_aimYCtrl.text.trim());
                              if (x == null || y == null) {
                                setState(() => _localError = 'Nhập tọa độ X, Y hợp lệ.');
                                return;
                              }
                              setState(() => _localError = null);
                              widget.onAimFloor(x, y);
                            },
                      child: const Text('Ngắm'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 3. Room & Mechanism Parameters Form
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Thông số phòng và cơ cấu',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _localError = null;
                          _syncFromStatusIfUnloaded(force: true);
                        });
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Nạp lại'),
                    ),
                  ],
                ),
                const Text(
                  'X theo cạnh dài, Y theo cạnh rộng; tọa độ tính từ góc (0,0). Vòi ngoài cạnh AB có Y âm.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                ),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _numericFields.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.75,
                  ),
                  itemBuilder: (_, index) {
                    final field = _numericFields[index];
                    return TextField(
                      controller: _controllers[field.key],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(labelText: field.value),
                    );
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _SignSelector(
                        label: 'Chiều pan (±1)',
                        value: _panSign,
                        onChanged: (v) => setState(() => _panSign = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _SignSelector(
                        label: 'Chiều tilt (±1)',
                        value: _tiltSign,
                        onChanged: (v) => setState(() => _tiltSign = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _mechanism,
                  decoration: const InputDecoration(labelText: 'Kiểu cơ cấu'),
                  dropdownColor: AppColors.surfaceElevated,
                  items: const [
                    DropdownMenuItem(
                      value: 'yaw_pitch',
                      child: Text(
                        'yaw_pitch (Quay phương vị + nghiêng)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'tilt_xy',
                      child: Text(
                        'tilt_xy (Hai trục nghiêng vuông góc)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _mechanism = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _samplesCtrl,
                  maxLines: 4,
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                  decoration: const InputDecoration(
                    labelText: 'Mẫu bù nước (cm, JSON)',
                    hintText: '[{"x": 10, "y": 10, "dx": 1, "dy": -2}]',
                  ),
                ),
                if (_localError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '⚠ $_localError',
                    style: const TextStyle(color: AppColors.red, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 12),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: busy ? null : () => _submit(settingsOnly: true),
                  child: const Text('Lưu thông số và áp dụng'),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: const Color(0xFF07120D),
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: busy ? null : () => _submit(settingsOnly: false),
                  child: const Text(
                    'Lưu 4 góc và hiệu chuẩn',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SignSelector extends StatelessWidget {
  const _SignSelector({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Row(
        children: [1, -1].map((sign) {
          final selected = value == sign;
          return Expanded(
            child: InkWell(
              onTap: () => onChanged(sign),
              child: Container(
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  sign > 0 ? '+1' : '-1',
                  style: TextStyle(
                    color: selected ? const Color(0xFF07101E) : AppColors.textSoft,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
