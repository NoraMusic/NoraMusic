import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// [ThemeFileSource] 的 `file_picker` 实现。
///
/// 与 `FilePickerScriptSource` 一样用 `withReadStream` 流式读取,超过
/// 上限立即中止，避免把异常大的压缩包整体读进内存。
final class FilePickerThemeFileSource implements ThemeFileSource {
  const FilePickerThemeFileSource();

  /// 主题包体积上限。
  static const int maxBytes = 128 * 1024 * 1024;

  /// 当前导入链路只接受带资源的 `.noratheme` ZIP 主题包。
  static const List<String> allowedExtensions = ['noratheme'];

  @override
  Future<PickedThemeFile?> pick() async {
    // macOS cannot build an UTType for the app-specific `.noratheme`
    // extension, so passing it as a native custom filter makes file_picker
    // throw before the picker opens. Let the platform picker show files and
    // enforce the extension after selection instead.
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    if (!file.name.toLowerCase().endsWith('.noratheme')) {
      throw const NoraThemeBundleException('请选择 .noratheme 主题包');
    }
    return PickedThemeFile(fileName: file.name, bytes: await _readCapped(file));
  }

  Future<Uint8List> _readCapped(PlatformFile file) async {
    final stream = file.readStream;
    if (stream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        builder.add(chunk);
        if (builder.length > maxBytes) throw _tooLarge(builder.length);
      }
      return builder.toBytes();
    }
    final bytes = file.bytes;
    if (bytes == null) {
      throw const NoraThemeBundleException('无法读取所选主题文件');
    }
    if (bytes.length > maxBytes) throw _tooLarge(bytes.length);
    return bytes;
  }

  NoraThemeBundleException _tooLarge(int length) =>
      NoraThemeBundleException('主题包过大', detail: '$length 字节,上限 $maxBytes');
}
