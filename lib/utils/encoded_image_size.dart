import 'dart:typed_data';
import 'dart:ui';

/// Intrinsic pixel size of an encoded image, read from its header.
///
/// The inspector labels captured images with their real dimensions, which is
/// the fastest way to spot an oversized payload a provider rejected. Flutter's
/// image codec never reports intrinsic size (`instantiateImageCodec` only hands
/// back the *decoded* dimensions, which its own `targetWidth` has already
/// scaled), so reading the header is the only way to get the true numbers.
///
/// Returns null for formats and layouts it cannot read confidently rather than
/// guessing.
/// Format magic numbers, spelled out so the dispatch below stays readable.
const List<int> _pngSignature = [0x89, 0x50, 0x4E, 0x47];
const List<int> _jpegSignature = [0xFF, 0xD8];
const List<int> _gifSignature = [0x47, 0x49, 0x46, 0x38]; // 'GIF8'
const List<int> _riffSignature = [0x52, 0x49, 0x46, 0x46]; // 'RIFF'

Size? encodedImageSize(Uint8List bytes) {
  if (_hasPrefix(bytes, _pngSignature)) return _pngSize(bytes);
  if (_hasPrefix(bytes, _jpegSignature)) return _jpegSize(bytes);
  if (_hasPrefix(bytes, _gifSignature)) return _gifSize(bytes);
  if (_hasPrefix(bytes, _riffSignature)) return _webpSize(bytes);
  return null;
}

/// The MIME type declared by a `data:` URI, or null when absent.
String? dataUriMimeType(String dataUri) {
  if (!dataUri.startsWith('data:')) return null;
  final end = dataUri.indexOf(';');
  final comma = dataUri.indexOf(',');
  if (comma < 0) return null;
  final stop = end >= 0 && end < comma ? end : comma;
  final mime = dataUri.substring(5, stop).trim();
  return mime.isEmpty ? null : mime;
}

bool _hasPrefix(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

int _be16(Uint8List b, int at) =>
    at + 1 < b.length ? (b[at] << 8) | b[at + 1] : -1;

int _be32(Uint8List b, int at) {
  if (at + 3 >= b.length) return -1;
  return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3];
}

int _le16(Uint8List b, int at) =>
    at + 1 < b.length ? b[at] | (b[at + 1] << 8) : -1;

int _le32(Uint8List b, int at) {
  if (at + 3 >= b.length) return -1;
  return b[at] | (b[at + 1] << 8) | (b[at + 2] << 16) | (b[at + 3] << 24);
}

Size? _size(int width, int height) {
  if (width <= 0 || height <= 0) return null;
  return Size(width.toDouble(), height.toDouble());
}

Size? _pngSize(Uint8List b) {
  // 8-byte signature, 4-byte chunk length, 'IHDR', then width/height.
  if (b.length < 24 || _be32(b, 12) != 0x49484452) return null;
  return _size(_be32(b, 16), _be32(b, 20));
}

Size? _jpegSize(Uint8List b) {
  var i = 2;
  while (i + 1 < b.length) {
    if (b[i] != 0xFF) {
      i++;
      continue;
    }
    // Skip the run of fill bytes that precede a marker.
    while (i + 1 < b.length && b[i + 1] == 0xFF) {
      i++;
    }
    if (i + 1 >= b.length) return null;
    final marker = b[i + 1];
    // Start-of-frame markers carry the dimensions; the standalone markers
    // (DPT/C4/C8/CC) and RST/EOC/SOI do not.
    final isSof =
        marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC;
    if (isSof) {
      // marker, 2-byte length, precision, height, width.
      return _size(_be16(b, i + 7), _be16(b, i + 5));
    }
    if (marker == 0xD8 || marker == 0xD9) return null;
    // Standalone markers have no length field, so reading one would follow a
    // garbage offset. Encoders that use restart intervals emit them inline.
    if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      i += 2;
      continue;
    }
    final length = _be16(b, i + 2);
    if (length < 2) return null;
    i += 2 + length;
  }
  return null;
}

Size? _gifSize(Uint8List b) => _size(_le16(b, 6), _le16(b, 8));

Size? _webpSize(Uint8List b) {
  if (b.length < 12 || _be32(b, 8) != 0x57454250) return null;
  var at = 12;
  while (at + 8 <= b.length) {
    final fourcc = _be32(b, at);
    final size = _le32(b, at + 4);
    final data = at + 8;
    switch (fourcc) {
      case 0x56503858: // 'VP8X' — extended header.
        if (data + 10 > b.length) return null;
        final width =
            1 + (b[data + 4] | (b[data + 5] << 8) | (b[data + 6] << 16));
        final height =
            1 + (b[data + 7] | (b[data + 8] << 8) | (b[data + 9] << 16));
        return _size(width, height);
      case 0x5650384C: // 'VP8L' — lossless.
        if (data >= b.length || b[data] != 0x2F) return null;
        if (data + 5 > b.length) return null;
        final bits = _le32(b, data + 1);
        return _size(1 + (bits & 0x3FFF), 1 + ((bits >> 14) & 0x3FFF));
      case 0x56503820: // 'VP8 ' — lossy.
        final start = _findStartCode(b, data, data + size);
        if (start < 0) return null;
        return _size(
          _le16(b, start + 3) & 0x3FFF,
          _le16(b, start + 5) & 0x3FFF,
        );
    }
    // Chunks are word-aligned, so a trailing odd byte is skipped.
    at = data + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

/// Locate the VP8 lossy bitstream start code (`9D 01 2A`) inside a chunk.
int _findStartCode(Uint8List b, int from, int to) {
  final end = to.clamp(from, b.length - 2);
  for (var i = from; i < end; i++) {
    if (b[i] == 0x9D && b[i + 1] == 0x01 && b[i + 2] == 0x2A) return i;
  }
  return -1;
}
