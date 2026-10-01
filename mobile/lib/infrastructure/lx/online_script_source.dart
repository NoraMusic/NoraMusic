import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';

final class HttpsScriptSource implements OnlineScriptSource {
  const HttpsScriptSource({this.diagnostics});
  final SourceDiagnosticsService? diagnostics;

  static const timeout = Duration(seconds: 20);
  static const maxBytes = SourceScriptValidator.maxScriptBytes;

  @override
  Future<PickedScript> fetch(
    Uri uri, {
    required CancellationSignal cancellation,
  }) async {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.port != 443 ||
        uri.host.toLowerCase() == 'localhost') {
      throw _rejected('请输入公开的 HTTPS 脚本地址');
    }
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    client.findProxy = (_) => 'DIRECT';
    client.connectionFactory = (url, _, _) async {
      final addresses = await InternetAddress.lookup(url.host);
      if (addresses.isEmpty || addresses.any((address) => !_public(address))) {
        throw _rejected('不能从本地或内网地址导入脚本');
      }
      // HttpClient does not add TLS to a custom connectionFactory socket.
      // Keep the checked IP and its DNS hostname for SNI/certificate validation.
      return SecureSocket.startConnect(addresses.first, url.port);
    };
    final subscription = cancellation.whenCancelled.then((_) {
      client.close(force: true);
    });
    unawaited(subscription);
    try {
      return await _download(client, uri, cancellation).timeout(timeout);
    } on TimeoutException {
      throw _network('下载超时，请重试');
    } on SocketException {
      throw _network('无法连接脚本地址，请检查网络');
    } on HandshakeException {
      throw _network('脚本地址的 HTTPS 证书无效');
    } on HttpException {
      throw _network('脚本下载失败，请检查地址');
    } finally {
      client.close(force: true);
    }
  }

  Future<PickedScript> _download(
    HttpClient client,
    Uri uri,
    CancellationSignal cancellation,
  ) async {
    var current = uri;
    for (var redirect = 0; redirect <= 3; redirect++) {
      if (cancellation.isCancelled) throw _network('导入已取消');
      final elapsed = Stopwatch()..start();
      final request = await client.getUrl(current);
      request.followRedirects = false;
      final response = await request.close();
      diagnostics?.record(
        '下载请求',
        'HTTP ${response.statusCode}',
        level: response.statusCode >= 400
            ? SourceLogLevel.error
            : SourceLogLevel.info,
        elapsedMs: elapsed.elapsedMilliseconds,
        details: '主机：${current.host}\n重定向次数：$redirect',
      );
      if (cancellation.isCancelled) throw _network('导入已取消');
      if (response.isRedirect) {
        if (redirect == 3) {
          throw _network('脚本地址重定向次数过多');
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        final next = location == null ? null : current.resolve(location);
        if (next == null ||
            next.scheme != 'https' ||
            next.host.isEmpty ||
            next.userInfo.isNotEmpty ||
            next.hasFragment ||
            next.port != 443) {
          throw _network('脚本地址跳转到了不安全地址');
        }
        current = next;
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        throw SourceException(httpErrorForStatus(response.statusCode));
      }
      if (response.contentLength > maxBytes) {
        throw _rejected('脚本超过 9 MB 上限');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (cancellation.isCancelled) throw _network('导入已取消');
        bytes.add(chunk);
        if (bytes.length > maxBytes) throw _rejected('脚本超过 9 MB 上限');
      }
      final name = current.pathSegments.isEmpty
          ? ''
          : current.pathSegments.last;
      return PickedScript(
        fileName: name.toLowerCase().endsWith('.js') ? name : 'online.js',
        bytes: bytes.toBytes(),
      );
    }
    throw _network('脚本下载失败');
  }

  static bool _public(InternetAddress address) {
    if (address.isLoopback || address.isLinkLocal || address.isMulticast) {
      return false;
    }
    final bytes = address.rawAddress;
    if (address.type == InternetAddressType.IPv6) {
      if (bytes.every((byte) => byte == 0) ||
          (bytes[0] & 0xfe) == 0xfc ||
          (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80)) {
        return false;
      }
      if (bytes.take(10).every((byte) => byte == 0) &&
          bytes[10] == 0xff &&
          bytes[11] == 0xff) {
        return _public(InternetAddress.fromRawAddress(bytes.sublist(12)));
      }
      return true;
    }
    final a = bytes[0], b = bytes[1];
    return a != 0 &&
        a != 10 &&
        a != 127 &&
        a < 224 &&
        !(a == 100 && (b & 0xc0) == 64) &&
        !(a == 169 && b == 254) &&
        !(a == 172 && b >= 16 && b <= 31) &&
        !(a == 192 && b == 168) &&
        !(a == 192 && b == 0) &&
        !(a == 198 && (b == 18 || b == 19));
  }

  static SourceException _rejected(String message) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: AppErrorKind.validation,
      retryable: false,
    ),
  );

  static SourceException _network(String message) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: AppErrorKind.network,
      retryable: true,
    ),
  );

  static AppError httpErrorForStatus(int statusCode) {
    final (message, kind, retryable) = switch (statusCode) {
      HttpStatus.unauthorized => (
        '音源服务拒绝下载：key/卡密无效或已过期，请登录服务面板申请有效卡密',
        AppErrorKind.auth,
        false,
      ),
      HttpStatus.forbidden => (
        '音源服务拒绝下载：当前 key/卡密没有脚本下载权限',
        AppErrorKind.permission,
        false,
      ),
      HttpStatus.notFound => (
        '脚本地址不存在，请检查链接路径和 key',
        AppErrorKind.notFound,
        false,
      ),
      _ => ('脚本下载失败（HTTP $statusCode），请稍后重试', AppErrorKind.network, true),
    };
    return AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: kind,
      retryable: retryable,
      fieldErrors: {'httpStatus': '$statusCode'},
    );
  }
}
