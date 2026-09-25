import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:noramusic/core/services/service_support.dart';

class SystemRepository {
  const SystemRepository();
  static const _channel = MethodChannel('noramusic/system');

  Future<void> shareText(String text, ServiceCall call) async {
    call.check();
    if (text.isEmpty || utf8.encode(text).length > 128 * 1024) {
      throw const ServiceFailure('SHARE_TOO_LARGE');
    }
    await call.wait(_channel.invokeMethod<void>('shareText', {'text': text}));
  }

  Future<void> exportDiagnostic(
    Map<String, dynamic> report,
    ServiceCall call,
  ) => shareText(const JsonEncoder.withIndent('  ').convert(report), call);
}
