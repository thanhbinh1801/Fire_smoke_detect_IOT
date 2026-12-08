import 'dart:convert';
import 'dart:math' as math;

class DetectionItem {
  const DetectionItem({
    required this.label,
    required this.confidence,
    required this.box,
  });

  final String label;
  final double confidence;
  final List<double> box;

  factory DetectionItem.fromJson(Map<String, dynamic> json) {
    final rawBox = json['box'];
    final parsedBox = <double>[];
    if (rawBox is List) {
      for (final item in rawBox) {
        if (item is num) {
          parsedBox.add(item.toDouble());
        }
      }
    }
    return DetectionItem(
      label: (json['label'] ?? 'unknown').toString(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      box: parsedBox,
    );
  }
}

class ServoAxisState {
  const ServoAxisState({
    required this.angle,
    required this.minAngle,
    required this.maxAngle,
    required this.centerAngle,
    required this.moving,
    required this.available,
    required this.pwmBackend,
  });

  final double? angle;
  final double minAngle;
  final double maxAngle;
  final double centerAngle;
  final bool moving;
  final bool available;
  final String pwmBackend;

  factory ServoAxisState.fromJson(Map<String, dynamic> json) {
    return ServoAxisState(
      angle: (json['angle'] as num?)?.toDouble(),
      minAngle: (json['min_angle'] as num?)?.toDouble() ?? 30.0,
      maxAngle: (json['max_angle'] as num?)?.toDouble() ?? 150.0,
      centerAngle: (json['center_angle'] as num?)?.toDouble() ?? 90.0,
      moving: json['moving'] == true,
      available: json['available'] == true,
      pwmBackend: (json['pwm_backend'] ?? 'simulation').toString(),
    );
  }
}

class ServoState {
  const ServoState({
    required this.angle,
    required this.available,
    required this.moving,
    required this.pan,
    required this.tilt,
  });

  final double? angle;
  final bool available;
  final bool moving;
  final ServoAxisState? pan;
  final ServoAxisState? tilt;

  bool get isDualAxis => pan != null && tilt != null;

  factory ServoState.fromJson(Map<String, dynamic> json) {
    final panJson = json['pan'];
    final tiltJson = json['tilt'];
    final pan = panJson is Map<String, dynamic>
        ? ServoAxisState.fromJson(panJson)
        : null;
    final tilt = tiltJson is Map<String, dynamic>
        ? ServoAxisState.fromJson(tiltJson)
        : null;
    return ServoState(
      angle: (json['angle'] as num?)?.toDouble() ?? pan?.angle,
      available: json['available'] == true || (pan?.available ?? false),
      moving: json['moving'] == true || (pan?.moving ?? false) || (tilt?.moving ?? false),
      pan: pan,
      tilt: tilt,
    );
  }
}

class PumpState {
  const PumpState({
    required this.state,
    required this.armed,
    required this.reason,
    required this.secondsRemaining,
    required this.cooldownRemaining,
    required this.runsLastMinute,
    required this.maxPerMinute,
    required this.available,
  });

  final String state;
  final bool armed;
  final String reason;
  final double secondsRemaining;
  final double cooldownRemaining;
  final int runsLastMinute;
  final int maxPerMinute;
  final bool available;

  bool get isOn => state == 'on';

  factory PumpState.fromJson(Map<String, dynamic> json) {
    return PumpState(
      state: (json['state'] ?? 'off').toString(),
      armed: json['armed'] == true,
      reason: (json['reason'] ?? '').toString(),
      secondsRemaining: (json['seconds_remaining'] as num?)?.toDouble() ?? 0.0,
      cooldownRemaining: (json['cooldown_remaining'] as num?)?.toDouble() ?? 0.0,
      runsLastMinute: (json['runs_last_minute'] as num?)?.toInt() ?? 0,
      maxPerMinute: (json['max_per_minute'] as num?)?.toInt() ?? 4,
      available: json['available'] == true,
    );
  }
}

class NozzleCalibration {
  const NozzleCalibration({
    required this.lengthCm,
    required this.widthCm,
    required this.nozzleXCm,
    required this.nozzleYCm,
    required this.nozzleHeightCm,
    required this.cameraXCm,
    required this.cameraYCm,
    required this.cameraHeightCm,
    required this.targetHeightCm,
    required this.corners,
    required this.imageAspect,
    required this.mechanism,
    required this.panSign,
    required this.tiltSign,
    required this.rotationDeg,
    required this.anchorY,
    required this.waterSamples,
  });

  final double lengthCm;
  final double widthCm;
  final double nozzleXCm;
  final double nozzleYCm;
  final double nozzleHeightCm;
  final double cameraXCm;
  final double cameraYCm;
  final double cameraHeightCm;
  final double targetHeightCm;
  final List<List<double>> corners;
  final double imageAspect;
  final String mechanism;
  final int panSign;
  final int tiltSign;
  final double rotationDeg;
  final double anchorY;
  final List<Map<String, double>> waterSamples;

  factory NozzleCalibration.fromJson(Map<String, dynamic> json) {
    final rawCorners = json['corners'];
    final corners = <List<double>>[];
    if (rawCorners is List) {
      for (final point in rawCorners) {
        if (point is List && point.length >= 2) {
          final u = (point[0] as num?)?.toDouble();
          final v = (point[1] as num?)?.toDouble();
          if (u != null && v != null) {
            corners.add([u, v]);
          }
        }
      }
    }

    final rawSamples = json['water_samples'];
    final waterSamples = <Map<String, double>>[];
    if (rawSamples is List) {
      for (final item in rawSamples) {
        if (item is Map) {
          waterSamples.add({
            'x': (item['x'] as num?)?.toDouble() ?? 0.0,
            'y': (item['y'] as num?)?.toDouble() ?? 0.0,
            'dx': (item['dx'] as num?)?.toDouble() ?? 0.0,
            'dy': (item['dy'] as num?)?.toDouble() ?? 0.0,
          });
        }
      }
    }

    return NozzleCalibration(
      lengthCm: (json['length_cm'] as num?)?.toDouble() ?? 43.0,
      widthCm: (json['width_cm'] as num?)?.toDouble() ?? 31.0,
      nozzleXCm: (json['nozzle_x_cm'] as num?)?.toDouble() ?? 21.5,
      nozzleYCm: (json['nozzle_y_cm'] as num?)?.toDouble() ?? 15.5,
      nozzleHeightCm: (json['nozzle_height_cm'] as num?)?.toDouble() ?? 29.0,
      cameraXCm: (json['camera_x_cm'] as num?)?.toDouble() ?? 21.5,
      cameraYCm: (json['camera_y_cm'] as num?)?.toDouble() ?? 15.5,
      cameraHeightCm: (json['camera_height_cm'] as num?)?.toDouble() ?? 36.0,
      targetHeightCm: (json['target_height_cm'] as num?)?.toDouble() ?? 0.0,
      corners: corners,
      imageAspect: (json['image_aspect'] as num?)?.toDouble() ?? (4.0 / 3.0),
      mechanism: (json['mechanism'] ?? 'yaw_pitch').toString(),
      panSign: ((json['pan_sign'] as num?)?.toInt() ?? 1) < 0 ? -1 : 1,
      tiltSign: ((json['tilt_sign'] as num?)?.toInt() ?? 1) < 0 ? -1 : 1,
      rotationDeg: (json['rotation_deg'] as num?)?.toDouble() ?? 0.0,
      anchorY: (json['anchor_y'] as num?)?.toDouble() ?? 0.5,
      waterSamples: waterSamples,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'length_cm': lengthCm,
      'width_cm': widthCm,
      'nozzle_x_cm': nozzleXCm,
      'nozzle_y_cm': nozzleYCm,
      'nozzle_height_cm': nozzleHeightCm,
      'camera_x_cm': cameraXCm,
      'camera_y_cm': cameraYCm,
      'camera_height_cm': cameraHeightCm,
      'target_height_cm': targetHeightCm,
      'corners': corners,
      'image_aspect': imageAspect,
      'mechanism': mechanism,
      'pan_sign': panSign,
      'tilt_sign': tiltSign,
      'rotation_deg': rotationDeg,
      'anchor_y': anchorY,
      'water_samples': waterSamples,
    };
  }

  NozzleCalibration copyWith({
    double? lengthCm,
    double? widthCm,
    double? nozzleXCm,
    double? nozzleYCm,
    double? nozzleHeightCm,
    double? cameraXCm,
    double? cameraYCm,
    double? cameraHeightCm,
    double? targetHeightCm,
    List<List<double>>? corners,
    double? imageAspect,
    String? mechanism,
    int? panSign,
    int? tiltSign,
    double? rotationDeg,
    double? anchorY,
    List<Map<String, double>>? waterSamples,
  }) {
    return NozzleCalibration(
      lengthCm: lengthCm ?? this.lengthCm,
      widthCm: widthCm ?? this.widthCm,
      nozzleXCm: nozzleXCm ?? this.nozzleXCm,
      nozzleYCm: nozzleYCm ?? this.nozzleYCm,
      nozzleHeightCm: nozzleHeightCm ?? this.nozzleHeightCm,
      cameraXCm: cameraXCm ?? this.cameraXCm,
      cameraYCm: cameraYCm ?? this.cameraYCm,
      cameraHeightCm: cameraHeightCm ?? this.cameraHeightCm,
      targetHeightCm: targetHeightCm ?? this.targetHeightCm,
      corners: corners ?? this.corners,
      imageAspect: imageAspect ?? this.imageAspect,
      mechanism: mechanism ?? this.mechanism,
      panSign: panSign ?? this.panSign,
      tiltSign: tiltSign ?? this.tiltSign,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      anchorY: anchorY ?? this.anchorY,
      waterSamples: waterSamples ?? this.waterSamples,
    );
  }

  String waterSamplesPrettyJson() {
    return const JsonEncoder.withIndent('  ').convert(waterSamples);
  }
}

class NozzleState {
  const NozzleState({
    required this.phase,
    required this.message,
    required this.dryRun,
    required this.calibrated,
    required this.target,
    required this.calibration,
  });

  final String phase;
  final String message;
  final bool dryRun;
  final bool calibrated;
  final List<double>? target;
  final NozzleCalibration? calibration;

  factory NozzleState.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['target'];
    List<double>? target;
    if (rawTarget is List && rawTarget.length >= 2) {
      final x = (rawTarget[0] as num?)?.toDouble();
      final y = (rawTarget[1] as num?)?.toDouble();
      if (x != null && y != null) {
        target = [x, y];
      }
    }
    final rawCal = json['calibration'];
    return NozzleState(
      phase: (json['phase'] ?? 'idle').toString(),
      message: (json['message'] ?? '').toString(),
      dryRun: json['dry_run'] == true,
      calibrated: json['calibrated'] == true,
      target: target,
      calibration: rawCal is Map<String, dynamic>
          ? NozzleCalibration.fromJson(rawCal)
          : null,
    );
  }
}

class AiSettings {
  const AiSettings({
    required this.confidenceThreshold,
    required this.fireConfidenceThreshold,
    required this.smokeConfidenceThreshold,
    required this.roiZoomEnabled,
    required this.enableClahe,
    required this.gamma,
    required this.autoWb,
    required this.sharpen,
  });

  final double confidenceThreshold;
  final double fireConfidenceThreshold;
  final double smokeConfidenceThreshold;
  final bool roiZoomEnabled;
  final bool enableClahe;
  final double gamma;
  final bool autoWb;
  final bool sharpen;

  factory AiSettings.fromJson(Map<String, dynamic> json) {
    return AiSettings(
      confidenceThreshold: (json['confidence_threshold'] as num?)?.toDouble() ?? 0.35,
      fireConfidenceThreshold:
          (json['fire_confidence_threshold'] as num?)?.toDouble() ?? 0.35,
      smokeConfidenceThreshold:
          (json['smoke_confidence_threshold'] as num?)?.toDouble() ?? 0.35,
      roiZoomEnabled: json['roi_zoom_enabled'] ?? true,
      enableClahe: json['enable_clahe'] == true,
      gamma: (json['gamma'] as num?)?.toDouble() ?? 1.0,
      autoWb: json['auto_wb'] == true,
      sharpen: json['sharpen'] == true,
    );
  }
}

class HistoryEvent {
  const HistoryEvent({
    required this.id,
    required this.type,
    required this.count,
    required this.maxConf,
    required this.timestamp,
    required this.timeStr,
  });

  final String id;
  final String type;
  final int count;
  final double maxConf;
  final double timestamp;
  final String timeStr;

  factory HistoryEvent.fromJson(Map<String, dynamic> json) {
    return HistoryEvent(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'fire').toString(),
      count: (json['count'] as num?)?.toInt() ?? 0,
      maxConf: (json['max_conf'] as num?)?.toDouble() ?? 0.0,
      timestamp: (json['timestamp'] as num?)?.toDouble() ?? 0.0,
      timeStr: (json['time_str'] ?? '').toString(),
    );
  }
}

class TelegramStatus {
  const TelegramStatus({
    required this.configured,
    required this.enabled,
    required this.lastError,
  });

  final bool configured;
  final bool enabled;
  final String? lastError;

  factory TelegramStatus.fromJson(Map<String, dynamic> json) {
    final err = json['last_error']?.toString();
    return TelegramStatus(
      configured: json['configured'] == true,
      enabled: json['enabled'] == true,
      lastError: (err != null && err.isNotEmpty) ? err : null,
    );
  }
}

class MonitorStatus {
  const MonitorStatus({
    required this.status,
    required this.error,
    required this.inferenceError,
    required this.platform,
    required this.actuatorMode,
    required this.actuatorModeLabel,
    required this.cameraSource,
    required this.frameSize,
    required this.cameraFps,
    required this.aiFps,
    required this.fireDetected,
    required this.detections,
    required this.servo,
    required this.pump,
    required this.autoArmed,
    required this.telegram,
    required this.history,
    required this.settings,
    required this.nozzle,
  });

  final String status;
  final String? error;
  final String? inferenceError;
  final String platform;
  final String actuatorMode;
  final String actuatorModeLabel;
  final String cameraSource;
  final List<int>? frameSize;
  final double cameraFps;
  final double aiFps;
  final bool fireDetected;
  final List<DetectionItem> detections;
  final ServoState servo;
  final PumpState pump;
  final bool autoArmed;
  final TelegramStatus telegram;
  final List<HistoryEvent> history;
  final AiSettings settings;
  final NozzleState? nozzle;

  bool get isRunning => status == 'running';
  bool get isError => status == 'error';
  bool get isStopped => status == 'stopped';

  double? get frameAspect {
    if (frameSize == null || frameSize!.length < 2 || frameSize![1] <= 0) {
      return null;
    }
    return frameSize![0] / frameSize![1];
  }

  factory MonitorStatus.fromJson(Map<String, dynamic> json) {
    final rawFrameSize = json['frame_size'];
    List<int>? frameSize;
    if (rawFrameSize is List && rawFrameSize.length >= 2) {
      final w = (rawFrameSize[0] as num?)?.toInt();
      final h = (rawFrameSize[1] as num?)?.toInt();
      if (w != null && h != null && w > 0 && h > 0) {
        frameSize = [w, h];
      }
    }

    final detections = <DetectionItem>[];
    if (json['detections'] is List) {
      for (final item in json['detections']) {
        if (item is Map<String, dynamic>) {
          detections.add(DetectionItem.fromJson(item));
        }
      }
    }

    final history = <HistoryEvent>[];
    if (json['history'] is List) {
      for (final item in json['history']) {
        if (item is Map<String, dynamic>) {
          history.add(HistoryEvent.fromJson(item));
        }
      }
    }

    final servoMap = json['servo'] is Map<String, dynamic>
        ? json['servo'] as Map<String, dynamic>
        : <String, dynamic>{};
    final pumpMap = json['pump'] is Map<String, dynamic>
        ? json['pump'] as Map<String, dynamic>
        : <String, dynamic>{};
    final telegramMap = json['telegram'] is Map<String, dynamic>
        ? json['telegram'] as Map<String, dynamic>
        : <String, dynamic>{};
    final settingsMap = json['settings'] is Map<String, dynamic>
        ? json['settings'] as Map<String, dynamic>
        : <String, dynamic>{};
    final nozzleMap = json['nozzle'] is Map<String, dynamic>
        ? json['nozzle'] as Map<String, dynamic>
        : null;

    final err = json['error']?.toString();
    final infErr = json['inference_error']?.toString();

    return MonitorStatus(
      status: (json['status'] ?? 'starting').toString(),
      error: (err != null && err.isNotEmpty) ? err : null,
      inferenceError: (infErr != null && infErr.isNotEmpty) ? infErr : null,
      platform: (json['platform'] ?? 'pi').toString(),
      actuatorMode: (json['actuator_mode'] ?? 'simulated').toString(),
      actuatorModeLabel:
          (json['actuator_mode_label'] ?? 'Chưa xác định chế độ GPIO').toString(),
      cameraSource: (json['camera_source'] ?? 'usb').toString(),
      frameSize: frameSize,
      cameraFps: (json['camera_fps'] as num?)?.toDouble() ?? 0.0,
      aiFps: (json['ai_fps'] as num?)?.toDouble() ?? 0.0,
      fireDetected: json['fire_detected'] == true,
      detections: detections,
      servo: ServoState.fromJson(servoMap),
      pump: PumpState.fromJson(pumpMap),
      autoArmed: json['auto_armed'] == true,
      telegram: TelegramStatus.fromJson(telegramMap),
      history: history,
      settings: AiSettings.fromJson(settingsMap),
      nozzle: nozzleMap != null ? NozzleState.fromJson(nozzleMap) : null,
    );
  }
}

class ApiResult {
  const ApiResult({required this.ok, required this.message});

  final bool ok;
  final String message;
}

/// Converts a local tap position inside a `BoxFit.contain` viewport into
/// normalized `[0, 1]` coordinates relative to the camera frame.
/// Returns `null` if the tap landed in the letterbox margin.
List<double>? computeNormalizedVideoTap({
  required double localX,
  required double localY,
  required double boxWidth,
  required double boxHeight,
  required int frameWidth,
  required int frameHeight,
}) {
  if (boxWidth <= 0 || boxHeight <= 0 || frameWidth <= 0 || frameHeight <= 0) {
    return null;
  }
  final scale = math.min(boxWidth / frameWidth, boxHeight / frameHeight);
  final renderedWidth = frameWidth * scale;
  final renderedHeight = frameHeight * scale;
  final offsetX = (boxWidth - renderedWidth) / 2.0;
  final offsetY = (boxHeight - renderedHeight) / 2.0;

  final u = (localX - offsetX) / renderedWidth;
  final v = (localY - offsetY) / renderedHeight;
  if (u < 0.0 || u > 1.0 || v < 0.0 || v > 1.0) {
    return null;
  }
  return [u, v];
}
