import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';

/// [ScriptFileSource] 的 file_picker 实现。
///
/// 用 `withReadStream` 流式读取 content URI，超过 9,000,000 字节立即中止，
/// 不把上限附近的文件整体读进内存再判断。
final class FilePickerScriptSource implements ScriptFileSource {
  const FilePickerScriptSource();

  static const _maxBytes = SourceScriptValidator.maxScriptBytes;

  /// 拉起系统文件选择器（仅允许 .js）；用户取消返回 null。
  @override
  Future<PickedScript?> pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['js'],
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.single;
    return PickedScript(fileName: file.name, bytes: await _readCapped(file));
  }

  /// 优先走流式读取；无流时退回内存 bytes 分支并补做大小校验。
  Future<Uint8List> _readCapped(PlatformFile file) async {
    final stream = file.readStream;
    if (stream != null) {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        builder.add(chunk);
        if (builder.length > _maxBytes) throw _tooLarge(builder.length);
      }
      return builder.toBytes();
    }
    final bytes = file.bytes;
    if (bytes == null) {
      throw const SourceException(
        AppError(
          code: ErrorCodes.sourceImportRejected,
          message: '无法读取所选脚本文件',
          kind: AppErrorKind.storage,
          retryable: true,
        ),
      );
    }
    if (bytes.length > _maxBytes) throw _tooLarge(bytes.length);
    return bytes;
  }

  SourceException _tooLarge(int length) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: '脚本超过 $_maxBytes 字节上限',
      kind: AppErrorKind.validation,
      retryable: false,
      fieldErrors: {'byteLength': '$length'},
    ),
  );
}
