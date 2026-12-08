import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../models/monitor_models.dart';
import '../services/api_client.dart';
import '../services/mjpeg_parser.dart';
import '../theme/app_theme.dart';

class LiveCameraView extends StatefulWidget {
  const LiveCameraView({
    super.key,
    required this.serverUrl,
    required this.isRunning,
    required this.connected,
    required this.useSnapshotMode,
    required this.apiClient,
    this.frameSize,
    this.overlayCorners = const [],
    this.showCornerOverlay = false,
    this.aimMarker,
    this.interactiveHint,
    this.onNormalizedTap,
  });

  final String serverUrl;
  final bool isRunning;
  final bool connected;
  final bool useSnapshotMode;
  final ApiClient apiClient;
  final List<int>? frameSize;
  final List<List<double>> overlayCorners;
  final bool showCornerOverlay;
  final List<double>? aimMarker;
  final String? interactiveHint;
  final void Function(double u, double v)? onNormalizedTap;

  @override
  State<LiveCameraView> createState() => _LiveCameraViewState();
}

class _LiveCameraViewState extends State<LiveCameraView> {
  Uint8List? _currentFrame;
  http.Client? _streamClient;
  StreamSubscription<List<int>>? _streamSub;
  Timer? _reconnectTimer;
  Timer? _snapshotTimer;
  bool _snapshotInFlight = false;
  bool _streamConnecting = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _syncFeed();
  }

  @override
  void didUpdateWidget(covariant LiveCameraView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverUrl != widget.serverUrl ||
        oldWidget.isRunning != widget.isRunning ||
        oldWidget.useSnapshotMode != widget.useSnapshotMode) {
      if (oldWidget.serverUrl != widget.serverUrl) {
        _currentFrame = null;
      }
      _syncFeed();
    }
  }

  @override
  void dispose() {
    _stopFeed();
    super.dispose();
  }

  void _stopFeed() {
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _snapshotTimer?.cancel();
    _snapshotTimer = null;
    _streamSub?.cancel();
    _streamSub = null;
    _streamClient?.close();
    _streamClient = null;
    _streamConnecting = false;
    _snapshotInFlight = false;
  }

  void _syncFeed() {
    _stopFeed();
    if (!widget.isRunning) {
      return;
    }
    if (widget.useSnapshotMode) {
      _startSnapshotLoop();
    } else {
      _startMjpegStream(_generation);
    }
  }

  void _startSnapshotLoop() {
    _pollSnapshot();
    _snapshotTimer = Timer.periodic(const Duration(milliseconds: 180), (_) {
      _pollSnapshot();
    });
  }

  Future<void> _pollSnapshot() async {
    if (_snapshotInFlight || !mounted || !widget.isRunning) return;
    _snapshotInFlight = true;
    final gen = _generation;
    try {
      final bytes = await widget.apiClient.fetchSnapshot();
      if (!mounted || gen != _generation) return;
      if (bytes != null) {
        setState(() {
          _currentFrame = bytes;
        });
      }
    } catch (_) {
      // Ignore transient errors while polling snapshots.
    } finally {
      _snapshotInFlight = false;
    }
  }

  Future<void> _startMjpegStream(int gen) async {
    if (_streamConnecting || !mounted || gen != _generation) return;
    _streamConnecting = true;
    final parser = MjpegStreamParser();
    final client = http.Client();
    _streamClient = client;

    try {
      final response = await widget.apiClient.openMjpegStream(client);
      if (!mounted || gen != _generation) {
        client.close();
        return;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }

      _streamSub = response.stream.listen(
        (chunk) {
          if (!mounted || gen != _generation) return;
          final frames = parser.addChunk(chunk);
          if (frames.isNotEmpty) {
            setState(() {
              _currentFrame = frames.last;
            });
          }
        },
        onError: (_) {
          if (!mounted || gen != _generation) return;
          _scheduleReconnect(gen);
        },
        onDone: () {
          if (!mounted || gen != _generation) return;
          _scheduleReconnect(gen);
        },
        cancelOnError: true,
      );
    } catch (_) {
      if (mounted && gen == _generation) {
        _scheduleReconnect(gen);
      }
    } finally {
      _streamConnecting = false;
    }
  }

  void _scheduleReconnect(int gen) {
    _streamSub?.cancel();
    _streamSub = null;
    _streamClient?.close();
    _streamClient = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 1), () {
      if (mounted && gen == _generation && widget.isRunning && !widget.useSnapshotMode) {
        _startMjpegStream(gen);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final frameW = (widget.frameSize != null && widget.frameSize!.length >= 2)
        ? widget.frameSize![0]
        : 640;
    final frameH = (widget.frameSize != null && widget.frameSize!.length >= 2)
        ? widget.frameSize![1]
        : 480;

    return LayoutBuilder(
      builder: (context, constraints) {
        final boxW = constraints.maxWidth;
        final boxH = constraints.maxHeight;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onNormalizedTap == null
              ? null
              : (details) {
                  final uv = computeNormalizedVideoTap(
                    localX: details.localPosition.dx,
                    localY: details.localPosition.dy,
                    boxWidth: boxW,
                    boxHeight: boxH,
                    frameWidth: frameW,
                    frameHeight: frameH,
                  );
                  if (uv != null) {
                    widget.onNormalizedTap!(uv[0], uv[1]);
                  }
                },
          child: Container(
            color: const Color(0xFF070B12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.isRunning && _currentFrame != null)
                  Image.memory(
                    _currentFrame!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.low,
                  )
                else
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.connected
                                ? (widget.isRunning
                                    ? 'Đang tải khung hình...'
                                    : 'Đang khởi tạo camera...')
                                : 'Chưa kết nối tới máy chủ camera',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (widget.showCornerOverlay ||
                    widget.overlayCorners.isNotEmpty && widget.onNormalizedTap != null ||
                    widget.aimMarker != null)
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _VideoOverlayPainter(
                        frameWidth: frameW,
                        frameHeight: frameH,
                        corners: widget.showCornerOverlay ? widget.overlayCorners : const [],
                        aimMarker: widget.aimMarker,
                      ),
                    ),
                  ),
                if (widget.interactiveHint != null)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            widget.interactiveHint!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VideoOverlayPainter extends CustomPainter {
  _VideoOverlayPainter({
    required this.frameWidth,
    required this.frameHeight,
    required this.corners,
    required this.aimMarker,
  });

  final int frameWidth;
  final int frameHeight;
  final List<List<double>> corners;
  final List<double>? aimMarker;

  @override
  void paint(Canvas canvas, Size size) {
    if (frameWidth <= 0 || frameHeight <= 0) return;
    final scale = math.min(size.width / frameWidth, size.height / frameHeight);
    final renderedW = frameWidth * scale;
    final renderedH = frameHeight * scale;
    final offsetX = (size.width - renderedW) / 2.0;
    final offsetY = (size.height - renderedH) / 2.0;

    Offset toCanvas(double u, double v) =>
        Offset(offsetX + u * renderedW, offsetY + v * renderedH);

    if (corners.isNotEmpty) {
      final path = Path();
      final points = corners.map((c) => toCanvas(c[0], c[1])).toList();
      path.moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      if (points.length == 4) {
        path.close();
        canvas.drawPath(
          path,
          Paint()
            ..color = AppColors.green.withValues(alpha: 0.14)
            ..style = PaintingStyle.fill,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.green
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke,
      );

      const labels = ['1:(0,0)', '2:X', '3:XY', '4:Y'];
      for (var i = 0; i < points.length; i++) {
        final pt = points[i];
        canvas.drawCircle(pt, 6, Paint()..color = AppColors.green);
        canvas.drawCircle(
          pt,
          6,
          Paint()
            ..color = Colors.black
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: i < labels.length ? labels[i] : '${i + 1}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              backgroundColor: Colors.black54,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(pt.dx + 8, pt.dy - 14));
      }
    }

    if (aimMarker != null && aimMarker!.length >= 2) {
      final pt = toCanvas(aimMarker![0], aimMarker![1]);
      final paint = Paint()
        ..color = AppColors.amber
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;
      canvas.drawCircle(pt, 12, paint);
      canvas.drawLine(Offset(pt.dx - 18, pt.dy), Offset(pt.dx + 18, pt.dy), paint);
      canvas.drawLine(Offset(pt.dx, pt.dy - 18), Offset(pt.dx, pt.dy + 18), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VideoOverlayPainter oldDelegate) {
    return oldDelegate.corners != corners ||
        oldDelegate.aimMarker != aimMarker ||
        oldDelegate.frameWidth != frameWidth ||
        oldDelegate.frameHeight != frameHeight;
  }
}
