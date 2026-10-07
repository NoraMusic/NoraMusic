import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';

class ServiceFailure implements Exception {
  const ServiceFailure(this.code);
  final String code;
  AppError get appError => AppError(
    code: code,
    message: failureText(this),
    kind: switch (code) {
      'AUTH_EXPIRED' || 'AUTH_INVALID' || 'NEEDS_LOGIN' => AppErrorKind.auth,
      'TIMEOUT' => AppErrorKind.timeout,
      'NETWORK_UNAVAILABLE' || 'TLS_ERROR' => AppErrorKind.network,
      'CONFLICT' => AppErrorKind.conflict,
      'INSTALL_PERMISSION_REQUIRED' => AppErrorKind.permission,
      'INVALID_RESPONSE' ||
      'INVALID_BACKUP' ||
      'INVALID_SERVER_URL' ||
      'INVALID_NAS_CONFIG' ||
      'INVALID_NAS_PATH' => AppErrorKind.validation,
      _ => AppErrorKind.unknown,
    },
    retryable: {
      'TIMEOUT',
      'NETWORK_UNAVAILABLE',
      'RATE_LIMITED',
    }.contains(code),
  );
  @override
  String toString() => code;
}

/// A single user action owns its transport cancellation and absolute deadline.
class ServiceCall {
  ServiceCall({Duration timeout = const Duration(seconds: 20)}) {
    _timer = Timer(timeout, () {
      timedOut = true;
      cancel();
    });
  }
  final token = CancelToken();
  late final Timer _timer;
  bool timedOut = false;
  bool get cancelled => token.isCancelled;
  void check() {
    if (cancelled) {
      throw ServiceFailure(timedOut ? 'TIMEOUT' : 'CANCELLED');
    }
  }

  void cancel() {
    _timer.cancel();
    if (!token.isCancelled) token.cancel();
  }

  void finish() => _timer.cancel();

  Future<T> wait<T>(Future<T> work) async {
    check();
    final result = await Future.any<T>([
      work,
      token.whenCancel.then<T>((_) {
        throw ServiceFailure(timedOut ? 'TIMEOUT' : 'CANCELLED');
      }),
    ]);
    check();
    return result;
  }
}

Dio isolatedDio() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      followRedirects: false,
      validateStatus: (status) => status != null && status < 600,
    ),
  );
  attachLogarteDio(dio);
  return dio;
}

Never transportFailure(DioException error, ServiceCall call) {
  call.check();
  throw ServiceFailure(switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => 'TIMEOUT',
    DioExceptionType.badCertificate => 'TLS_ERROR',
    _ => 'NETWORK_UNAVAILABLE',
  });
}

Uri serviceBase(
  String input, {
  bool allowLoopbackHttp = false,
  bool allowHttp = false,
}) {
  final text = input.trim();
  // Inspect before Uri normalizes dot segments. Encoded separators are forbidden.
  final match = RegExp(r'^https?://[^/?#]+([^?#]*)').firstMatch(text);
  if (match == null || text.contains(r'\')) {
    throw const ServiceFailure('INVALID_SERVER_URL');
  }
  final rawPath = match.group(1)!;
  late final String decoded;
  try {
    decoded = Uri.decodeComponent(rawPath);
  } on ArgumentError {
    throw const ServiceFailure('INVALID_SERVER_URL');
  }
  if (RegExp(r'%2f|%5c|%25', caseSensitive: false).hasMatch(rawPath) ||
      decoded.split('/').any((p) => p == '.' || p == '..') ||
      rawPath.replaceFirst(RegExp(r'/+$'), '').contains('//')) {
    throw const ServiceFailure('INVALID_SERVER_URL');
  }
  final uri = Uri.tryParse(text);
  if (uri == null ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    throw const ServiceFailure('INVALID_SERVER_URL');
  }
  final schemeAllowed =
      uri.scheme == 'https' ||
      (uri.scheme == 'http' &&
          (allowHttp ||
              (allowLoopbackHttp &&
                  {'127.0.0.1', 'localhost', '::1'}.contains(uri.host)) ||
              (kDebugMode && _isPrivateHost(uri.host))));
  if (!schemeAllowed) {
    throw const ServiceFailure('INVALID_SERVER_URL');
  }
  return uri.replace(path: '${uri.path.replaceFirst(RegExp(r'/+$'), '')}/');
}

/// Debug builds may point at a LAN test server over plaintext http; release
/// builds stay https-only. Covers loopback plus RFC1918 / link-local / IPv6 ULA.
bool _isPrivateHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h == '127.0.0.1' || h == '::1' || h == '[::1]') {
    return true;
  }
  final parts = h.split('.');
  if (parts.length == 4 && parts.every((p) => int.tryParse(p) != null)) {
    final a = int.parse(parts[0]);
    final b = int.parse(parts[1]);
    if (a == 10) return true;
    if (a == 192 && b == 168) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 169 && b == 254) return true;
  }
  return h.startsWith('fc') || h.startsWith('fd');
}

Uri endpoint(Uri base, List<String> segments, {Map<String, String>? query}) {
  if (segments.any(
    (s) =>
        s.isEmpty ||
        s == '.' ||
        s == '..' ||
        s.contains('/') ||
        s.contains(r'\'),
  )) {
    throw const ServiceFailure('INVALID_RESOURCE_ID');
  }
  return base.replace(
    pathSegments: [
      ...base.pathSegments.where((s) => s.isNotEmpty),
      ...segments,
    ],
    queryParameters: query,
  );
}

String stableId(String value) => sha256.convert(utf8.encode(value)).toString();

abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();
  static const _storage = FlutterSecureStorage();
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String? value) => value == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: value);
}

Map<String, dynamic> object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const ServiceFailure('INVALID_RESPONSE');
  }
  return value;
}

String failureText(Object error) {
  final code = error is ServiceFailure
      ? error.code
      : error is PlatformException
      ? error.code
      : 'LOCAL_OPERATION_FAILED';
  return switch (code) {
    'CANCELLED' => '已取消',
    'TIMEOUT' => '操作超时，请重试',
    'AUTH_EXPIRED' || 'NEEDS_LOGIN' => '请重新登录',
    'AUTH_INVALID' => '邮箱或密码不正确',
    'INVITE_CODE_REQUIRED' => '请输入邀请码',
    'INVITE_CODE_INVALID' => '邀请码不正确',
    'REGISTRATION_UNAVAILABLE' => '服务器未开放注册',
    'PASSWORD_WEAK' => '密码至少需要 12 个字符',
    'ACCOUNT_EXISTS' => '该邮箱已注册',
    'EMAIL_INVALID' => '邮箱格式不正确',
    'CLOUD_NOT_CONFIGURED' => '尚未配置云服务器',
    'INVALID_SERVER_URL' => '请输入有效的服务器域名或地址（可含端口和路径）',
    'RATE_LIMITED' => '请求过于频繁，请稍后重试',
    'CONFLICT' => '存在冲突，请选择保留的版本',
    'NETWORK_UNAVAILABLE' => '网络不可用，数据已保留',
    'TLS_ERROR' => '服务器证书校验失败',
    'SERVICE_UNAVAILABLE' => '云服务器暂时不可用，请稍后重试',
    'INCOMPATIBLE_SERVER' => '云服务器版本不兼容，请更新服务端',
    'INVALID_RESPONSE' => '云服务器返回了无效响应',
    'STREAM_INTERRUPTED' => '更新下载中断，请重试',
    'UNTRUSTED_UPDATE' => '更新签名不可信，已停止下载或安装',
    'INVALID_BACKUP' => '备份格式或校验和不正确',
    'INVALID_NAS_CONFIG' => '请填写有效的 NAS 地址、账号和 NAS 共享目录',
    'INVALID_NAS_PATH' => '远端目录包含不允许的路径片段',
    'ACCESS_DENIED' => 'NAS 拒绝访问，请检查账号权限',
    'DISK_FULL' => 'NAS 空间不足，备份已暂停',
    'UPLOAD_INCOMPLETE' => 'NAS 上传未完成，完整文件不会写入清单',
    'LOCAL_FILE_CHANGED' => '文件在备份期间发生变化，已跳过此文件',
    'SMB_UNSUPPORTED' => 'NAS 未提供符合要求的 SMB 3.x 加密连接',
    'SYNC_CURSOR_EXPIRED' => '同步游标已过期，请重新拉取云端快照',
    'PENDING_SYNC' => '此歌单有待同步修改，请先同步或处理冲突',
    'INSTALL_PERMISSION_REQUIRED' => '请允许安装应用后重试',
    'UNSUPPORTED_ABI' => '当前设备架构暂不支持自动更新',
    'INVALID_PLAYLIST' => '歌单或歌曲信息不符合要求',
    'SELECT_DEVICE' => '请先选择投屏设备',
    'CAST_REJECTED' => '设备拒绝播放，请检查音频格式与设备网络',
    'CAST_UNSUPPORTED_FORMAT' => '电视不支持当前音频格式，已停止投屏，请切换音质或设备',
    'CAST_PLAYBACK_TIMEOUT' => '电视未进入播放状态，请检查电视网络、音频地址和格式',
    'CAST_STATUS_UNAVAILABLE' => '无法确认电视播放状态，请检查设备连接后重试',
    'CAST_ROOM_ACTIVE' => '请先退出一起听再投屏',
    'CAST_RESOURCE_UNAVAILABLE' => '设备无法访问此音频地址',
    _ => '操作未完成 ($code)',
  };
}
