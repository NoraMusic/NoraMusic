import 'dart:convert';
import 'dart:io';

import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 本地音源诊断历史的存取。刻意与音乐库 / 云文档分开落盘，
/// 不把诊断数据混进用户内容目录。
final class SourceDiagnosticsStore {
  /// [directory] 仅供单测注入落盘位置，为 null 时用应用支持目录。
  SourceDiagnosticsStore({this.directory});
  final Directory? directory;

  /// 诊断文档固定落在 `diagnostics/sources.json`。
  Future<File> _file() async {
    final base = directory ?? await getApplicationSupportDirectory();
    return File(p.join(base.path, 'diagnostics', 'sources.json'));
  }

  /// 读取诊断文档；文件不存在返回 null，超过大小上限直接抛错，
  /// 防止异常膨胀的历史拖垮解析。
  Future<Map<String, dynamic>?> load() async {
    final file = await _file();
    if (!await file.exists()) return null;
    if (await file.length() > SourceDiagnosticsService.maxBytes) {
      throw const FormatException('Diagnostic history exceeds limit');
    }
    return Map<String, dynamic>.from(
      jsonDecode(await file.readAsString()) as Map,
    );
  }

  /// 先写 `.tmp` 再原子改名，进程中途崩溃不会留下半截 JSON。
  Future<void> save(Map<String, dynamic> document) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(document), flush: true);
    await temporary.rename(file.path);
  }
}
