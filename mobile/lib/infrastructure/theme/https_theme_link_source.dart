import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:noramusic/domain/services/theme_file_source.dart';
import 'package:noramusic/domain/services/theme_link_source.dart';
import 'package:noramusic/theme/theme_package.dart';

/// 通过公开 HTTPS 链接读取主题包。
///
/// 下载器不携带 Cookie、Authorization 或其它用户凭据，并在建立连接前
/// 解析 DNS，拒绝回环、链路本地、私有网段和多播地址，避免把导入入口
/// 变成访问本机或内网服务的代理。
final class HttpsThemeLinkSource implements ThemeLinkSource {
  const HttpsThemeLinkSource();

  /// 单次下载整体时限（含 DNS、重定向与流式读取）。
  static const timeout = Duration(seconds: 30);
  /// 手动跟随重定向的最大跳数，防止重定向循环。
  static const maxRedirects = 3;
  /// 与主题包装载上限保持一致。
  static const maxBytes = ThemePackageLoader.maxPackageBytes;

  /// 下载链接内容并返回主题文件；所有底层异常统一转成可读的
  /// [ThemeLinkException]，结束时强制关闭客户端。
  @override
  Future<PickedThemeFile> fetch(Uri uri) async {
    validateUri(uri);
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    client.findProxy = (_) => 'DIRECT';
    client.connectionFactory = (url, _, _) async {
      final addresses = await InternetAddress.lookup(url.host);
      if (addresses.isEmpty ||
          addresses.any((address) => !_isPublic(address))) {
        throw const ThemeLinkException('不能从本地或内网地址导入主题');
      }
      return SecureSocket.startConnect(addresses.first, url.port);
    };

    try {
      final downloaded = await _download(client, uri).timeout(timeout);
      return PickedThemeFile(fileName: _fileName(uri), bytes: downloaded);
    } on ThemeLinkException {
      rethrow;
    } on TimeoutException {
      throw const ThemeLinkException('主题下载超时，请重试');
    } on HandshakeException {
      throw const ThemeLinkException('主题链接的 HTTPS 证书无效');
    } on SocketException {
      throw const ThemeLinkException('无法连接主题链接，请检查网络');
    } on HttpException {
      throw const ThemeLinkException('主题下载失败，请检查链接');
    } finally {
      client.close(force: true);
    }
  }

  /// 静态前置校验：只放行无 userinfo / 无 fragment、默认 443 端口的公开
  /// HTTPS 链接，重定向的每一跳同样复检。
  static void validateUri(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.port != 443 ||
        uri.host.toLowerCase() == 'localhost') {
      throw const ThemeLinkException('请输入公开的 HTTPS 主题链接');
    }
  }

  /// 禁用 HttpClient 自动重定向，逐跳重新校验目标地址并限制跳数；
  /// 流式读取边收边计字节，超限立即中止而不是先收满再判。
  Future<Uint8List> _download(HttpClient client, Uri start) async {
    var current = start;
    for (var redirect = 0; redirect <= maxRedirects; redirect++) {
      final request = await client.getUrl(current);
      request.followRedirects = false;
      final response = await request.close();
      if (response.isRedirect) {
        if (redirect == maxRedirects) {
          throw const ThemeLinkException('主题链接重定向次数过多');
        }
        final location = response.headers.value(HttpHeaders.locationHeader);
        final next = location == null ? null : current.resolve(location);
        if (next == null) {
          throw const ThemeLinkException('主题链接跳转地址无效');
        }
        validateUri(next);
        current = next;
        continue;
      }
      if (response.statusCode != HttpStatus.ok) {
        throw ThemeLinkException('主题下载失败（HTTP ${response.statusCode}）');
      }
      if (response.contentLength > maxBytes) {
        throw const ThemeLinkException('主题包超过 128 MiB 大小限制');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        bytes.add(chunk);
        if (bytes.length > maxBytes) {
          throw const ThemeLinkException('主题包超过 128 MiB 大小限制');
        }
      }
      return bytes.takeBytes();
    }
    throw const ThemeLinkException('主题下载失败');
  }

  /// 仅当链接末段是 `.noratheme` 时保留原名，否则回退为通用名。
  static String _fileName(Uri uri) {
    final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    return name.toLowerCase().endsWith('.noratheme')
        ? name
        : 'online.noratheme';
  }

  /// 判定地址是否公网可路由：拦截回环、链路本地、多播、IPv6 ULA、
  /// IPv4 映射地址以及各私有 / 保留网段，防止导入入口被用作内网探测代理。
  static bool _isPublic(InternetAddress address) {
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
        return _isPublic(InternetAddress.fromRawAddress(bytes.sublist(12)));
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
}
