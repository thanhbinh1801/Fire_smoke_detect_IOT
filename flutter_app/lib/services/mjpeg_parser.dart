import 'dart:typed_data';

/// Stateful extractor for JPEG frames from a multipart/x-mixed-replace MJPEG HTTP byte stream.
/// Scans for JPEG SOI (`0xFF 0xD8`) and EOI (`0xFF 0xD9`) markers so it stays resilient
/// regardless of HTTP chunk alignment or multipart boundary formatting.
class MjpegStreamParser {
  MjpegStreamParser({this.maxBufferBytes = 4 * 1024 * 1024});

  final int maxBufferBytes;
  final List<int> _buffer = <int>[];
  int _soiIndex = -1;

  List<Uint8List> addChunk(List<int> chunk) {
    if (chunk.isEmpty) return const [];
    _buffer.addAll(chunk);

    // Guard against unbounded buffer growth if stream sends non-JPEG garbage.
    if (_buffer.length > maxBufferBytes) {
      _buffer.clear();
      _soiIndex = -1;
      return const [];
    }

    final frames = <Uint8List>[];
    var cursor = 0;

    while (cursor < _buffer.length - 1) {
      if (_soiIndex == -1) {
        final soi = _findMarker(_buffer, cursor, 0xFF, 0xD8);
        if (soi == -1) {
          // Keep last byte if it's 0xFF in case 0xD8 arrives in the next chunk.
          final keepLast = _buffer.isNotEmpty && _buffer.last == 0xFF;
          if (keepLast) {
            _buffer
              ..clear()
              ..add(0xFF);
          } else {
            _buffer.clear();
          }
          return frames;
        }
        _soiIndex = soi;
        cursor = soi + 2;
      }

      final eoi = _findMarker(_buffer, cursor, 0xFF, 0xD9);
      if (eoi == -1) {
        break;
      }

      final frameEnd = eoi + 2;
      frames.add(Uint8List.fromList(_buffer.sublist(_soiIndex, frameEnd)));
      _soiIndex = -1;
      cursor = frameEnd;
    }

    if (_soiIndex > 0) {
      _buffer.removeRange(0, _soiIndex);
      _soiIndex = 0;
    } else if (_soiIndex == -1 && cursor > 0) {
      _buffer.removeRange(0, cursor);
    }

    return frames;
  }

  void reset() {
    _buffer.clear();
    _soiIndex = -1;
  }

  static int _findMarker(List<int> data, int start, int b0, int b1) {
    final limit = data.length - 1;
    for (var i = start; i < limit; i++) {
      if (data[i] == b0 && data[i + 1] == b1) {
        return i;
      }
    }
    return -1;
  }
}
