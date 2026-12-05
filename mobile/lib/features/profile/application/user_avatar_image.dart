import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';

const maxUserAvatarOriginalBytes = 16 * 1024 * 1024;
const maxUserAvatarPreviewDimension = 2048;
const _avatarCropDimension = 512;

class UserAvatarImageException implements Exception {
  const UserAvatarImageException(this.message);

  final String message;
}

/// 读取相册中的原始文件。通过流读取，在载入大文件前检查大小。
Future<Uint8List?> pickUserAvatarImage() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.image,
    allowCompression: false,
    withReadStream: true,
    allowMultiple: false,
  );
  if (result == null || result.files.isEmpty) return null;
  final file = result.files.first;
  const sizeError = UserAvatarImageException('请选择 16 MB 以内的原图');
  if (file.size > maxUserAvatarOriginalBytes) throw sizeError;
  final stream = file.readStream;
  if (stream == null) {
    throw const UserAvatarImageException('未能读取所选图片，请重试');
  }
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (bytes.length + chunk.length > maxUserAvatarOriginalBytes) {
      throw sizeError;
    }
    bytes.add(chunk);
  }
  if (bytes.isEmpty) {
    throw const UserAvatarImageException('未能读取所选图片，请重试');
  }
  final original = bytes.takeBytes();
  if (!_isSupportedOriginal(original)) {
    throw const UserAvatarImageException(
      '请选择 JPG、PNG、WebP、HEIC、AVIF、GIF 或 BMP 图片',
    );
  }
  return original;
}

bool _isSupportedOriginal(Uint8List bytes) {
  bool startsWith(List<int> signature, [int offset = 0]) {
    if (bytes.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (startsWith(const [0xFF, 0xD8, 0xFF]) ||
      startsWith(const [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10]) ||
      startsWith(const [0x47, 0x49, 0x46, 0x38, 0x37, 0x61]) ||
      startsWith(const [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]) ||
      startsWith(const [0x42, 0x4D]) ||
      (startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
          startsWith(const [0x57, 0x45, 0x42, 0x50], 8))) {
    return true;
  }
  if (bytes.length < 16 || String.fromCharCodes(bytes, 4, 8) != 'ftyp') {
    return false;
  }
  final end = math.min(
    ByteData.sublistView(bytes).getUint32(0),
    math.min(bytes.length, 512),
  );
  const imageBrands = {
    'avif',
    'avis',
    'heic',
    'heix',
    'hevc',
    'hevx',
    'mif1',
    'msf1',
  };
  for (var offset = 8; offset + 4 <= end; offset += 4) {
    if (offset != 12 &&
        imageBrands.contains(String.fromCharCodes(bytes, offset, offset + 4))) {
      return true;
    }
  }
  return false;
}

/// 预览和裁剪使用同一个解码帧，原图字节仍可直接上传。
Future<ui.Image> decodeUserAvatarImage(Uint8List bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final longest = math.max(descriptor.width, descriptor.height);
      final scale = math.min(1.0, maxUserAvatarPreviewDimension / longest);
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * scale).round()),
        targetHeight: math.max(1, (descriptor.height * scale).round()),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

/// 用与预览相同的源图像坐标导出正方形。圆形遮罩由头像组件绘制。
Future<Uint8List> encodeUserAvatarCrop(ui.Image source, ui.Rect crop) async {
  final target = math.min(_avatarCropDimension, crop.width.ceil());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(
    source,
    crop,
    ui.Rect.fromLTWH(0, 0, target.toDouble(), target.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  try {
    final rendered = await picture.toImage(target, target);
    try {
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw const FormatException('Unable to encode avatar');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      rendered.dispose();
    }
  } finally {
    picture.dispose();
  }
}
