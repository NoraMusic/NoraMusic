import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/services/source_importer.dart';
import 'package:noramusic/domain/services/source_script_validator.dart';
import 'package:noramusic/domain/services/source_diagnostics_service.dart';

/// 在线音源脚本导入的 HTTPS 实现：在发起请求前校验地址与 DNS 解析结果，
/// 拒绝本地/内网目标，防止用户输入（或诱导性链接）把下载打向私有网络。
final class HttpsScriptSource implements OnlineScriptSource {
  const HttpsScriptSource({this.diagnostics});
  /// 可选的导入诊断日志收集，记录每一步 HTTP 结果。
  final SourceDiagnosticsService? diagnostics;

  /// 整个下载（含重定向与正文读取）的总超时。
  static const timeout = Duration(seconds: 20);
  /// 脚本正文大小上限，与校验器共用同一常量。
  static const maxBytes = SourceScriptValidator.maxScriptBytes;

  /// 下载用户输入的脚本 URL；任何拒绝或网络失败都收敛为面向用户的
  /// [SourceException]，不向外抛底层异常。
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
      // HttpClient 不会给自定义 connectionFactory 的 socket 自动套 TLS；
      // 这里保留已校验的 IP 及其 DNS 域名，让 SNI 与证书校验照常进行。
      return SecureSocket.startConnect(addresses.first, url.port);
    };
    // 取消信号一到就强制关闭底层连接；保持回调存活直到下载流程结束。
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

  /// 手动跟随重定向（最多 3 次），每一跳都重新做 HTTPS 安全校验；
  /// 流式读取并按累计字节数封顶，超限立即中止而不是整包读入内存。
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

  /// SSRF 守卫：仅放行公网单播地址，拦截回环、链路本地、组播、站点本地
  /// 段以及内嵌 IPv4 的 IPv6 形态（后者递归复用 IPv4 规则判断）。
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

  /// 校验类拒绝：不可重试，提示用户修正输入。
  static SourceException _rejected(String message) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: AppErrorKind.validation,
      retryable: false,
    ),
  );

  /// 网络类失败：可重试，不暴露底层异常细节。
  static SourceException _network(String message) => SourceException(
    AppError(
      code: ErrorCodes.sourceImportRejected,
      message: message,
      kind: AppErrorKind.network,
      retryable: true,
    ),
  );

  /// 把 HTTP 状态码翻译成面向用户的导入错误：401/403 区分 key/卡密与权限
  /// 问题且不可重试，其余按网络错误提示可稍后重试。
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
