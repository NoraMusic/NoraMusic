import 'dart:typed_data';

/// Minimum artwork size accepted for a downloaded/local cover.
///
/// Kuwo's highest stable album-art endpoint currently returns 700x700. The
/// player uses that same source, so rejecting it at 800x800 makes downloads
/// lose their cover even though direct playback can display it.
const minimumEmbeddedCoverDimension = 500;

/// Returns whether an embedded cover has enough pixels for the player.
///
/// This intentionally inspects headers only: playback must decide which
/// [ImageProvider] to use synchronously and should not decode the image twice.
bool hasCoverMinimumDimension(Uint8List bytes, {required int minimum}) {
  final dimensions = _coverDimensions(bytes);
  return dimensions != null &&
      dimensions.$1 >= minimum &&
      dimensions.$2 >= minimum;
}

(int, int)? _coverDimensions(Uint8List bytes) {
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47 &&
      bytes[12] == 0x49 &&
      bytes[13] == 0x48 &&
      bytes[14] == 0x44 &&
      bytes[15] == 0x52) {
    final width = _u32(bytes, 16);
    final height = _u32(bytes, 20);
    return width > 0 && height > 0 ? (width, height) : null;
  }
  if (bytes.length < 4 || bytes[0] != 0xff || bytes[1] != 0xd8) return null;
  var offset = 2;
  while (offset + 9 < bytes.length) {
    if (bytes[offset] != 0xff) {
      offset++;
      continue;
    }
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) return null;
    final marker = bytes[offset++];
    if (marker == 0xd9 || marker == 0xda) return null;
    if (offset + 1 >= bytes.length) return null;
    final length = (bytes[offset] << 8) | bytes[offset + 1];
    if (length < 2 || offset + length > bytes.length) return null;
    final isFrame =
        marker >= 0xc0 && marker <= 0xc3 ||
        marker >= 0xc5 && marker <= 0xc7 ||
        marker >= 0xc9 && marker <= 0xcb ||
        marker >= 0xcd && marker <= 0xcf;
    if (isFrame && length >= 7) {
      final height = (bytes[offset + 3] << 8) | bytes[offset + 4];
      final width = (bytes[offset + 5] << 8) | bytes[offset + 6];
      return width > 0 && height > 0 ? (width, height) : null;
    }
    offset += length;
  }
  return null;
}

int _u32(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];
