import 'dart:convert';
import 'dart:io';

import 'package:noramusic/domain/services/source_diagnostics_service.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Local diagnostics are deliberately separate from library/cloud documents.
final class SourceDiagnosticsStore {
  SourceDiagnosticsStore({this.directory});
  final Directory? directory;

  Future<File> _file() async {
    final base = directory ?? await getApplicationSupportDirectory();
    return File(p.join(base.path, 'diagnostics', 'sources.json'));
  }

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

  Future<void> save(Map<String, dynamic> document) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(document), flush: true);
    await temporary.rename(file.path);
  }
}
