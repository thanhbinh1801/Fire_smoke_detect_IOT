import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/monitor_models.dart';

const String defaultServerUrl = 'http://192.168.5.216:5000';

String normalizeServerUrl(String raw) {
  var clean = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (clean.isEmpty) {
    return defaultServerUrl;
  }
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(clean)) {
    clean = 'http://$clean';
  }
  return clean;
}

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? httpClient,
  })  : baseUrl = normalizeServerUrl(baseUrl),
        _client = httpClient ?? http.Client();

  String baseUrl;
  final http.Client _client;

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<MonitorStatus> fetchStatus() async {
    final response = await _client
        .get(
          _uri('/api/status'),
          headers: const {'Accept': 'application/json', 'Cache-Control': 'no-store'},
        )
        .timeout(const Duration(milliseconds: 3500));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException('HTTP ${response.statusCode}', statusCode: response.statusCode);
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw ApiException('Phản hồi /api/status không hợp lệ.');
    }
    return MonitorStatus.fromJson(decoded);
  }

  Future<Uint8List?> fetchSnapshot() async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final response = await _client
        .get(
          _uri('/api/snapshot?t=$ts'),
          headers: const {'Cache-Control': 'no-store'},
        )
        .timeout(const Duration(milliseconds: 3000));
    if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
      return response.bodyBytes;
    }
    return null;
  }

  Future<http.StreamedResponse> openMjpegStream(http.Client streamClient) {
    final request = http.Request('GET', _uri('/video_feed'));
    request.headers['Cache-Control'] = 'no-cache';
    return streamClient.send(request).timeout(const Duration(seconds: 5));
  }

  Future<ApiResult> _postJson(String path, [Map<String, dynamic>? body]) async {
    final response = await _client
        .post(
          _uri(path),
          headers: const {'Content-Type': 'application/json'},
          body: body == null ? null : jsonEncode(body),
        )
        .timeout(const Duration(seconds: 8));

    Map<String, dynamic>? jsonBody;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        jsonBody = decoded;
      }
    } catch (_) {
      // Non-JSON body
    }

    final okFlag = jsonBody?['ok'];
    final message = (jsonBody?['message'] ?? '').toString();
    if (response.statusCode < 200 || response.statusCode >= 300 || okFlag == false) {
      throw ApiException(
        message.isNotEmpty ? message : 'Lỗi HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    return ApiResult(
      ok: true,
      message: message.isNotEmpty ? message : 'Đã thực hiện thành công.',
    );
  }

  Future<ApiResult> servoAction(String action, {double? angle}) {
    final payload = <String, dynamic>{'action': action};
    if (angle != null) {
      payload['angle'] = angle;
    }
    return _postJson('/api/servo', payload);
  }

  Future<ApiResult> pumpAction(String action) {
    return _postJson('/api/pump', {'action': action});
  }

  Future<ApiResult> setAutoArm(bool armed) {
    return _postJson('/api/pump/arm', {'armed': armed});
  }

  Future<ApiResult> nozzleDryRun(bool enabled) {
    return _postJson('/api/nozzle', {'action': 'dry_run', 'enabled': enabled});
  }

  Future<ApiResult> nozzleAimNormalized(double u, double v) {
    return _postJson('/api/nozzle', {'action': 'aim', 'u': u, 'v': v});
  }

  Future<ApiResult> nozzleAimFloor(double x, double y) {
    return _postJson('/api/nozzle', {'action': 'aim', 'x': x, 'y': y});
  }

  Future<ApiResult> nozzleSaveCalibration(
    NozzleCalibration calibration, {
    required bool settingsOnly,
  }) {
    return _postJson('/api/nozzle', {
      'action': settingsOnly ? 'configure' : 'calibrate',
      'calibration': calibration.toJson(),
    });
  }

  Future<ApiResult> cameraAction(String action) {
    return _postJson('/api/camera/$action');
  }

  Future<ApiResult> updateSettings(Map<String, dynamic> patch) {
    return _postJson('/api/settings', patch);
  }

  Future<ApiResult> testTelegram() {
    return _postJson('/api/telegram/test');
  }

  Future<ApiResult> clearHistory() {
    return _postJson('/api/history/clear');
  }

  Future<ApiResult> restartSystem() {
    return _postJson('/api/restart');
  }

  void dispose() {
    _client.close();
  }
}
