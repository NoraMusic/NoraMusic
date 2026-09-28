import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

Future<String> audioFileChecksum(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);
