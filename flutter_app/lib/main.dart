import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/monitor_models.dart';
import 'screens/calibration_tab.dart';
import 'screens/history_tab.dart';
import 'screens/monitor_tab.dart';
import 'screens/settings_tab.dart';
import 'services/api_client.dart';
import 'theme/app_theme.dart';
import 'widgets/status_banner.dart';

const String _storageKeyServerUrl = 'fire_iot_server_url';
const String _storageKeyVibrate = 'fire_iot_vibrate_enabled';
const MethodChannel _vibrationChannel =
    MethodChannel('com.iot.fire_smoke_iot_flutter/vibration');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FireSmokeIotApp());
}

class FireSmokeIotApp extends StatelessWidget {
  const FireSmokeIotApp({super.key, this.initialClient});

  final ApiClient? initialClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Giám sát Lửa IoT',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: MonitorHomePage(initialClient: initialClient),
    );
  }
}

class MonitorHomePage extends StatefulWidget {
  const MonitorHomePage({super.key, this.initialClient});

  final ApiClient? initialClient;

  @override
  State<MonitorHomePage> createState() => _MonitorHomePageState();
}

class _MonitorHomePageState extends State<MonitorHomePage> {
  int _tabIndex = 0;
  String _serverUrl = defaultServerUrl;
  late ApiClient _apiClient;
  bool _ownsClient = false;

  bool _connected = false;
  MonitorStatus? _status;
  bool _vibrateEnabled = true;
  bool _useSnapshotMode = false;

  String? _busyKey;
  String? _actionMessage;
  String? _errorMessage;

  VideoInteractionMode _videoMode = VideoInteractionMode.none;
  List<List<double>> _draftCorners = const [];
  List<double>? _aimMarker;

  Timer? _pollTimer;
  bool _pollInFlight = false;
  DateTime _lastVibration = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    if (widget.initialClient != null) {
      _apiClient = widget.initialClient!;
      _serverUrl = _apiClient.baseUrl;
    } else {
      _apiClient = ApiClient(baseUrl: _serverUrl);
      _ownsClient = true;
    }
    _loadPrefsAndStartPolling();
  }

  Future<void> _loadPrefsAndStartPolling() async {
    try {
      final prefs = await SharedPreferences.getInstance()
          .timeout(const Duration(milliseconds: 500));
      final savedUrl = prefs.getString(_storageKeyServerUrl);
      final savedVibrate = prefs.getBool(_storageKeyVibrate);
      if (!mounted) return;
      setState(() {
        if (savedUrl != null && savedUrl.isNotEmpty) {
          _serverUrl = normalizeServerUrl(savedUrl);
          if (_ownsClient) {
            _apiClient.baseUrl = _serverUrl;
          }
        }
        if (savedVibrate != null) {
          _vibrateEnabled = savedVibrate;
        }
      });
    } catch (_) {
      // SharedPreferences unavailable in headless test environments.
    }

    await _fetchStatus();
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) => _fetchStatus());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    if (_ownsClient) {
      _apiClient.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchStatus() async {
    if (_pollInFlight || !mounted) return;
    _pollInFlight = true;
    try {
      final next = await _apiClient.fetchStatus();
      if (!mounted) return;
      setState(() {
        _status = next;
        _connected = true;
        if (_draftCorners.isEmpty &&
            _videoMode != VideoInteractionMode.corners &&
            next.nozzle?.calibration?.corners.isNotEmpty == true) {
          _draftCorners = next.nozzle!.calibration!.corners;
        }
      });
      if (next.fireDetected && _vibrateEnabled) {
        _triggerFireVibration();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _connected = false;
      });
    } finally {
      _pollInFlight = false;
    }
  }

  Future<void> _triggerFireVibration() async {
    final now = DateTime.now();
    if (now.difference(_lastVibration).inMilliseconds < 3000) return;
    _lastVibration = now;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        await _vibrationChannel.invokeMethod<void>('fireAlert');
        return;
      }
      await HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 180));
      await HapticFeedback.heavyImpact();
    } catch (_) {
      // Ignore on unsupported desktop targets.
    }
  }

  Future<void> _saveServerUrl(String rawUrl) async {
    final normalized = normalizeServerUrl(rawUrl);
    setState(() {
      _serverUrl = normalized;
      if (_ownsClient) {
        _apiClient.baseUrl = normalized;
      }
      _connected = false;
      _errorMessage = null;
      _actionMessage = 'Đã lưu địa chỉ máy chủ: $normalized';
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKeyServerUrl, normalized);
    } catch (_) {}
    await _fetchStatus();
  }

  Future<void> _toggleVibrate(bool enabled) async {
    setState(() => _vibrateEnabled = enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_storageKeyVibrate, enabled);
    } catch (_) {}
  }

  Future<void> _runAction(
    String key,
    Future<ApiResult> Function() action, {
    bool refreshAfter = true,
  }) async {
    setState(() {
      _busyKey = key;
      _errorMessage = null;
      _actionMessage = null;
    });
    try {
      final res = await action();
      if (!mounted) return;
      setState(() {
        _actionMessage = res.message;
      });
      if (refreshAfter) {
        await _fetchStatus();
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _busyKey = null;
        });
      }
    }
  }

  Future<void> _startCornerPick() async {
    setState(() {
      _busyKey = 'nozzle-corners-stop';
      _errorMessage = null;
      _actionMessage = null;
    });
    try {
      // Match static/nozzle.js: stop pump and disarm before corner selection.
      await _apiClient.pumpAction('stop');
      if (!mounted) return;
      setState(() {
        _draftCorners = [];
        _videoMode = VideoInteractionMode.corners;
        _aimMarker = null;
        _actionMessage =
            'Chọn 4 góc theo thứ tự: (0,0) → cạnh X → đối diện → cạnh Y.';
      });
      await _fetchStatus();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  void _handleVideoTap(double u, double v) {
    if (_videoMode == VideoInteractionMode.aim) {
      setState(() {
        _aimMarker = [u, v];
      });
      _runAction(
        'nozzle-aim',
        () => _apiClient.nozzleAimNormalized(u, v),
      );
    } else if (_videoMode == VideoInteractionMode.corners) {
      if (_draftCorners.length >= 4) return;
      final next = [..._draftCorners, [u, v]];
      setState(() {
        _draftCorners = next;
        if (next.length == 4) {
          _actionMessage =
              'Đã chọn đủ 4 góc. Kiểm tra thông số rồi bấm "Lưu 4 góc và hiệu chuẩn".';
        }
      });
    }
  }

  Future<bool> _saveCalibration(
    NozzleCalibration calibration, {
    required bool settingsOnly,
  }) async {
    setState(() {
      _busyKey = settingsOnly ? 'cal-settings' : 'cal-full';
      _errorMessage = null;
      _actionMessage = null;
    });
    try {
      final res = await _apiClient.nozzleSaveCalibration(
        calibration,
        settingsOnly: settingsOnly,
      );
      if (!mounted) return false;
      setState(() {
        _actionMessage = res.message;
        if (!settingsOnly) {
          _videoMode = VideoInteractionMode.none;
        }
      });
      await _fetchStatus();
      return true;
    } catch (err) {
      if (!mounted) return false;
      setState(() {
        _errorMessage = err.toString();
      });
      return false;
    } finally {
      if (mounted) {
        setState(() => _busyKey = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final history = status?.history ?? const <HistoryEvent>[];
    final hostLabel = _serverUrl.replaceFirst(RegExp(r'^https?://'), '');

    final systemError =
        status?.error ?? status?.inferenceError ?? status?.telegram.lastError;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Top App Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.red.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: AppColors.red.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.local_fire_department_rounded,
                      color: Color(0xFFFF7B7B),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Fire & Smoke IoT',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          status != null
                              ? '$hostLabel · ${status.actuatorModeLabel}'
                              : hostLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _toggleVibrate(!_vibrateEnabled),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _vibrateEnabled
                            ? AppColors.accent.withValues(alpha: 0.16)
                            : const Color(0x0DFFFFFF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _vibrateEnabled
                              ? AppColors.accent.withValues(alpha: 0.5)
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _vibrateEnabled
                                ? Icons.vibration_rounded
                                : Icons.notifications_off_outlined,
                            size: 14,
                            color: _vibrateEnabled
                                ? AppColors.accent
                                : AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _vibrateEnabled ? 'Rung' : 'Im',
                            style: TextStyle(
                              color: _vibrateEnabled
                                  ? AppColors.accent
                                  : AppColors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _connected ? AppColors.green : AppColors.red,
                      boxShadow: [
                        BoxShadow(
                          color: (_connected ? AppColors.green : AppColors.red)
                              .withValues(alpha: 0.6),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Persistent Alert Status Banner
            StatusBanner(
              connected: _connected,
              serverUrl: _serverUrl,
              status: status,
            ),

            // Tab Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_tabIndex == 0)
                      MonitorTab(
                        serverUrl: _serverUrl,
                        connected: _connected,
                        status: status,
                        apiClient: _apiClient,
                        busyKey: _busyKey,
                        useSnapshotMode: _useSnapshotMode,
                        onToggleSnapshotMode: () => setState(
                          () => _useSnapshotMode = !_useSnapshotMode,
                        ),
                        videoMode: _videoMode,
                        onChangeVideoMode: (mode) => setState(() {
                          _videoMode = mode;
                          if (mode != VideoInteractionMode.aim) {
                            _aimMarker = null;
                          }
                        }),
                        draftCorners: _draftCorners,
                        onVideoTap: _handleVideoTap,
                        onRunAction: _runAction,
                        aimMarker: _aimMarker,
                      )
                    else if (_tabIndex == 1)
                      CalibrationTab(
                        serverUrl: _serverUrl,
                        connected: _connected,
                        status: status,
                        apiClient: _apiClient,
                        busyKey: _busyKey,
                        useSnapshotMode: _useSnapshotMode,
                        videoMode: _videoMode,
                        draftCorners: _draftCorners,
                        onStartCornerPick: _startCornerPick,
                        onUndoCorner: () {
                          if (_draftCorners.isNotEmpty) {
                            setState(() {
                              _draftCorners =
                                  _draftCorners.sublist(0, _draftCorners.length - 1);
                            });
                          }
                        },
                        onCancelCornerPick: () {
                          setState(() {
                            _videoMode = VideoInteractionMode.none;
                            _draftCorners =
                                status?.nozzle?.calibration?.corners ?? const [];
                          });
                        },
                        onVideoTap: _handleVideoTap,
                        onSaveCalibration: _saveCalibration,
                        onAimFloor: (x, y) => _runAction(
                          'aim-floor',
                          () => _apiClient.nozzleAimFloor(x, y),
                        ),
                      )
                    else if (_tabIndex == 2)
                      HistoryTab(
                        history: history,
                        busy: _busyKey != null,
                        onClearHistory: () => _runAction(
                          'clear-history',
                          () => _apiClient.clearHistory(),
                        ),
                      )
                    else
                      SettingsTab(
                        serverUrl: _serverUrl,
                        status: status,
                        apiClient: _apiClient,
                        busyKey: _busyKey,
                        vibrateEnabled: _vibrateEnabled,
                        onToggleVibrate: _toggleVibrate,
                        onSaveServerUrl: _saveServerUrl,
                        onRunAction: _runAction,
                      ),

                    if (_actionMessage != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: AppColors.green.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          '✓ $_actionMessage',
                          style: const TextStyle(
                            color: AppColors.green,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (_errorMessage != null || systemError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.red.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: AppColors.red.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          '⚠ ${_errorMessage ?? systemError}',
                          style: const TextStyle(
                            color: Color(0xFFFF9E9E),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.accent.withValues(alpha: 0.2),
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.videocam_outlined),
            selectedIcon: Icon(Icons.videocam_rounded, color: AppColors.accent),
            label: 'Giám sát',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded, color: AppColors.accent),
            label: 'Hiệu chuẩn',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: history.isNotEmpty,
              label: Text('${history.length}'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: history.isNotEmpty,
              label: Text('${history.length}'),
              child: const Icon(Icons.notifications_rounded, color: AppColors.accent),
            ),
            label: 'Nhật ký',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded, color: AppColors.accent),
            label: 'Cài đặt',
          ),
        ],
      ),
    );
  }
}
