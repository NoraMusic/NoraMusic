import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// 在独立 isolate 中计算本地音频文件的 SHA-256 校验和。
///
/// 下载文件可能达数百 MB，放到后台 isolate 可避免哈希计算阻塞 UI 线程。
Future<String> audioFileChecksum(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);
