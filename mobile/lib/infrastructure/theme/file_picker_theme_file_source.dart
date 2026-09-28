import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// [ThemeFileSource] 的 `file_picker` 实现。
///
/// 与 `FilePickerScriptSource` 一样用 `withReadStream` 流式读取,超过
/// 上限立即中止 —— 主题包是纯 JSON,1 MiB 已经远超任何合理主题所需的
/// 体积,超限的文件不该被整体读进内存。
final class FilePickerThemeFileSource implements ThemeFileSource {
  const FilePickerThemeFileSource();

  /// 主题包体积上限。
  static const int maxBytes = 1 << 20; // 1 MiB

  /// 允许的扩展名。`.json` 也放行 —— 主题包就是 JSON,用户从别处另存
  /// 成 `.json` 是很自然的操作,拒绝它没有道理。
  static const List<String> allowedExtensions = ['noratheme', 'json'];

  @override
  Future<PickedThemeFile?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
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

  NoraThemeBundleException _tooLarge(int length) => NoraThemeBundleException(
    '主题文件过大',
    detail: '$length 字节,上限 $maxBytes',
  );
}
