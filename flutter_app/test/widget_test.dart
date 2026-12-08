import 'dart:convert';
import 'dart:typed_data';

import 'package:fire_smoke_iot_flutter/main.dart';
import 'package:fire_smoke_iot_flutter/models/monitor_models.dart';
import 'package:fire_smoke_iot_flutter/services/api_client.dart';
import 'package:fire_smoke_iot_flutter/services/mjpeg_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _sampleStatusJson({bool fireDetected = false}) {
  return {
    'status': 'running',
    'error': null,
    'inference_error': null,
    'platform': 'pi',
    'actuator_mode': 'real',
    'actuator_mode_label': 'GPIO thật · Raspberry Pi',
    'camera_source': 'usb',
    'frame_size': [640, 480],
    'camera_fps': 24.5,
    'ai_fps': 8.2,
    'fire_detected': fireDetected,
    'detections': fireDetected
        ? [
            {
              'label': 'fire',
              'confidence': 0.87,
              'box': [100, 120, 220, 260],
            }
          ]
        : [],
    'servo': {
      'angle': 90.0,
      'available': true,
      'moving': false,
      'pan': {
        'angle': 90.0,
        'min_angle': 30.0,
        'max_angle': 150.0,
        'center_angle': 90.0,
        'moving': false,
        'available': true,
        'pwm_backend': 'kernel',
      },
      'tilt': {
        'angle': 85.0,
        'min_angle': 30.0,
        'max_angle': 150.0,
        'center_angle': 90.0,
        'moving': false,
        'available': true,
        'pwm_backend': 'kernel',
      },
    },
    'pump': {
      'state': 'off',
      'armed': false,
      'reason': '',
      'seconds_remaining': 0.0,
      'cooldown_remaining': 0.0,
      'runs_last_minute': 0,
      'max_per_minute': 4,
      'available': true,
    },
    'auto_armed': false,
    'telegram': {
      'configured': true,
      'enabled': true,
      'last_error': null,
    },
    'history': [
      {
        'id': '1733550000000',
        'type': 'fire',
        'count': 1,
        'max_conf': 0.87,
        'timestamp': 1733550000.0,
        'time_str': '12:30:00 - 07/12',
      }
    ],
    'settings': {
      'confidence_threshold': 0.35,
      'fire_confidence_threshold': 0.35,
      'smoke_confidence_threshold': 0.35,
      'roi_zoom_enabled': true,
      'enable_clahe': false,
      'gamma': 1.0,
      'auto_wb': false,
      'sharpen': false,
    },
    'nozzle': {
      'phase': 'idle',
      'message': 'Đã nạp hiệu chuẩn',
      'dry_run': true,
      'calibrated': true,
      'target': null,
      'calibration': {
        'length_cm': 28.0,
        'width_cm': 18.0,
        'nozzle_x_cm': 14.0,
        'nozzle_y_cm': -8.0,
        'nozzle_height_cm': 31.0,
        'camera_x_cm': 14.0,
        'camera_y_cm': 9.0,
        'camera_height_cm': 36.0,
        'target_height_cm': 0.0,
        'corners': [
          [0.1, 0.1],
          [0.9, 0.1],
          [0.9, 0.9],
          [0.1, 0.9],
        ],
        'image_aspect': 4 / 3,
        'mechanism': 'tilt_xy',
        'pan_sign': -1,
        'tilt_sign': -1,
        'rotation_deg': 90.0,
        'anchor_y': 0.5,
        'water_samples': [],
      },
    },
  };
}

void main() {
  group('MjpegStreamParser', () {
    test('extracts frames across split multipart chunks', () {
      final parser = MjpegStreamParser();
      final frame1 = <int>[0xFF, 0xD8, 0x01, 0x02, 0xFF, 0xD9];
      final frame2 = <int>[0xFF, 0xD8, 0xAA, 0xBB, 0xCC, 0xFF, 0xD9];

      final streamBytes = <int>[
        ...utf8.encode('--frame\r\nContent-Type: image/jpeg\r\n\r\n'),
        ...frame1,
        ...utf8.encode('\r\n--frame\r\nContent-Type: image/jpeg\r\n\r\n'),
        ...frame2,
      ];

      final out = <Uint8List>[];
      // Feed 3 bytes at a time including split SOI/EOI markers.
      for (var i = 0; i < streamBytes.length; i += 3) {
        final end = (i + 3).clamp(0, streamBytes.length);
        out.addAll(parser.addChunk(streamBytes.sublist(i, end)));
      }

      expect(out.length, 2);
      expect(out[0], Uint8List.fromList(frame1));
      expect(out[1], Uint8List.fromList(frame2));
    });
  });

  group('computeNormalizedVideoTap', () {
    test('ignores letterbox margins and maps contained frame coords', () {
      // 1000x600 viewport displaying 640x480 (4:3 -> 800x600 centered, 100px margins left/right).
      final marginTap = computeNormalizedVideoTap(
        localX: 50,
        localY: 150,
        boxWidth: 1000,
        boxHeight: 600,
        frameWidth: 640,
        frameHeight: 480,
      );
      expect(marginTap, isNull);

      final insideTap = computeNormalizedVideoTap(
        localX: 300,
        localY: 150,
        boxWidth: 1000,
        boxHeight: 600,
        frameWidth: 640,
        frameHeight: 480,
      );
      expect(insideTap, isNotNull);
      expect(insideTap![0], closeTo(0.25, 1e-6));
      expect(insideTap[1], closeTo(0.25, 1e-6));
    });
  });

  group('ApiClient & MonitorStatus', () {
    test('normalizes URLs cleanly', () {
      expect(normalizeServerUrl('192.168.1.50:5000/'), 'http://192.168.1.50:5000');
      expect(normalizeServerUrl('https://pi.local:5000///'), 'https://pi.local:5000');
      expect(normalizeServerUrl(''), defaultServerUrl);
    });

    test('parses status and dispatches control requests', () async {
      final recorded = <Map<String, dynamic>>[];
      final mockHttp = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/api/status') {
          return http.Response(
            jsonEncode(_sampleStatusJson()),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.method == 'POST') {
          recorded.add({
            'path': request.url.path,
            'body': request.body.isEmpty ? null : jsonDecode(request.body),
          });
          return http.Response(
            jsonEncode({'ok': true, 'message': 'OK'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      });

      final client = ApiClient(baseUrl: 'http://10.0.0.2:5000', httpClient: mockHttp);
      final status = await client.fetchStatus();
      expect(status.isRunning, isTrue);
      expect(status.servo.pan?.angle, 90.0);
      expect(status.servo.tilt?.angle, 85.0);
      expect(status.nozzle?.calibrated, isTrue);

      await client.servoAction('up');
      await client.setAutoArm(true);
      await client.nozzleAimNormalized(0.4, 0.6);

      expect(recorded[0]['path'], '/api/servo');
      expect(recorded[0]['body'], {'action': 'up'});
      expect(recorded[1]['path'], '/api/pump/arm');
      expect(recorded[1]['body'], {'armed': true});
      expect(recorded[2]['path'], '/api/nozzle');
      expect(recorded[2]['body'], {'action': 'aim', 'u': 0.4, 'v': 0.6});

      client.dispose();
    });
  });

  testWidgets('FireSmokeIotApp renders monitor, calibration, history, and settings tabs',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final postedPaths = <String>[];
    final mockHttp = MockClient((request) async {
      if (request.url.path == '/api/status') {
        return http.Response(
          jsonEncode(_sampleStatusJson()),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/snapshot') {
        return http.Response('Not ready', 503);
      }
      if (request.method == 'POST') {
        postedPaths.add(request.url.path);
        return http.Response(
          jsonEncode({'ok': true, 'message': 'Đã thực hiện lệnh'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('', 200);
    });

    final client = ApiClient(baseUrl: 'http://127.0.0.1:5000', httpClient: mockHttp);

    await tester.pumpWidget(FireSmokeIotApp(initialClient: client));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('HỆ THỐNG AN TOÀN'), findsOneWidget);
    expect(find.text('24.5'), findsOneWidget);
    expect(find.text('8.2'), findsOneWidget);

    // Switch to Snapshot mode so no open MJPEG socket hangs in widget tests, then tap a servo control.
    await tester.tap(find.text('MJPEG'));
    await tester.pump();
    expect(find.text('Snapshot'), findsOneWidget);

    await tester.ensureVisible(find.text('← Trái'));
    await tester.tap(find.text('← Trái'));
    await tester.pump();
    expect(postedPaths, contains('/api/servo'));

    // Switch to Calibration tab
    await tester.tap(find.text('Hiệu chuẩn'));
    await tester.pump();
    expect(find.text('Hiệu chuẩn 4 góc sàn'), findsOneWidget);
    expect(find.text('Lưu thông số và áp dụng'), findsOneWidget);

    // Switch to History tab
    await tester.tap(find.text('Nhật ký'));
    await tester.pump();
    expect(find.text('PHÁT HIỆN LỬA'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('Cài đặt'));
    await tester.pump();
    expect(find.text('Tinh chỉnh Ngưỡng AI (Thời gian thực)'), findsOneWidget);
    expect(find.text('35%'), findsWidgets);

    // Dispose widget tree and let polling timer clean up.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    client.dispose();
  });
}
