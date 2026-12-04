import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';

/// 服务层统一异常：只携带语义化错误码，用户可见文案由 [failureText] 生成。
class ServiceFailure implements Exception {
  /// 以错误码创建一次服务层失败。
  const ServiceFailure(this.code);
  final String code;
  /// 将错误码映射为带分类与可重试标记的 [AppError]。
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
      'INVALID_NICKNAME' ||
      'INVALID_NICKNAME_UPDATED_AT' ||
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
  /// 字符串形式即错误码本身。
  @override
  String toString() => code;
}

/// 单次用户操作独占一个传输上下文：自带取消令牌与绝对超时期限。
class ServiceCall {
  /// 创建传输上下文，到期自动取消请求；默认超时 20 秒。
  ServiceCall({Duration timeout = const Duration(seconds: 20)}) {
    _timer = Timer(timeout, () {
      timedOut = true;
      cancel();
    });
  }
  final token = CancelToken();
  late final Timer _timer;
  bool timedOut = false;
  /// 请求是否已被取消（含超时触发的取消）。
  bool get cancelled => token.isCancelled;
  /// 若已取消则抛出对应失败（TIMEOUT/CANCELLED），应在关键步骤前后调用。
  void check() {
    if (cancelled) {
      throw ServiceFailure(timedOut ? 'TIMEOUT' : 'CANCELLED');
    }
  }

  /// 停止超时定时器并取消关联请求。
  void cancel() {
    _timer.cancel();
    if (!token.isCancelled) token.cancel();
  }

  /// 操作正常结束：只停定时器，不取消请求。
  void finish() => _timer.cancel();

  /// 等待给定异步任务；等待期间被取消或超时则立即抛出对应失败。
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

/// 创建独立的 Dio 实例：保守超时、不自动跟随重定向、放行全部状态码，并挂载调试日志。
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

/// 把 Dio 传输异常转换为统一的 [ServiceFailure]；先检查上下文是否已超时或取消。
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

/// 解析并校验用户输入的服务器基础地址：禁止路径穿越、userinfo、查询串与片段，
/// 并按构建模式与允许策略限制 http/https 协议。
Uri serviceBase(
  String input, {
  bool allowLoopbackHttp = false,
  bool allowHttp = false,
}) {
  final text = input.trim();
  // 在 Uri 归一化点段之前先检查原始路径，编码后的分隔符一律禁止。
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

/// debug 构建允许通过明文 http 连局域网测试服务器；release 构建保持仅 https。
/// 覆盖回环地址以及 RFC1918、链路本地与 IPv6 ULA 私有网段。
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

/// 在基础地址后追加路径段与查询参数；空段或含穿越片段的资源 ID 会被拒绝。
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

/// 用 SHA-256 摘要生成稳定 ID，用于路由或文件名等不便暴露原文的标识。
String stableId(String value) => sha256.convert(utf8.encode(value)).toString();

/// 设备级密钥存储抽象：按 key 读写敏感值，写入 null 表示删除。
abstract interface class SecretStore {
  /// 读取指定 key 的密钥；不存在时返回 null。
  Future<String?> read(String key);
  /// 写入指定 key 的密钥；value 为 null 时删除该条目。
  Future<void> write(String key, String? value);
}

/// 基于系统安全存储（Keychain/Keystore）的 [SecretStore] 实现。
class DeviceSecretStore implements SecretStore {
  /// 创建默认的设备密钥存储。
  const DeviceSecretStore();
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// 从系统安全存储读取密钥。
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  /// 写入密钥；value 为 null 时删除该条目。
  @override
  Future<void> write(String key, String? value) => value == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: value);
}

/// 断言响应体是 JSON 对象，否则抛出 INVALID_RESPONSE。
Map<String, dynamic> object(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const ServiceFailure('INVALID_RESPONSE');
  }
  return value;
}

/// 把 ServiceFailure/PlatformException 的错误码映射为面向用户的中文文案。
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
    'INVALID_NICKNAME' => '昵称需为 1–24 个字符，且不能包含换行或控制字符',
    'INVALID_NICKNAME_UPDATED_AT' => '昵称修改时间无效，请校准设备时间后重新保存',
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
