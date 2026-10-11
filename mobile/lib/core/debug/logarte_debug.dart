import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logarte/logarte.dart';

/// 全局 Logarte 调试控制台实例：忽略密码类字段，且不把 debug 日志写入持久存储。
final Logarte noraLogarte = Logarte(
  ignorePassword: true,
  disableDebugConsoleLogs: true,
);

/// debug 构建下为指定 Dio 挂上脱敏网络日志拦截器，release 构建不做任何处理。
void attachLogarteDio(Dio dio) {
  if (kDebugMode) {
    dio.interceptors.add(_SanitizedLogarteDioInterceptor(noraLogarte));
  }
}

/// debug 构建下把一条消息写入调试控制台，不落盘。
void logarteMessage(String message) {
  if (kDebugMode) noraLogarte.log(message, write: false);
}

/// debug 构建下记录一条脱敏后的网络请求/响应日志，供调试控制台展示。
void logarteNetwork({
  required String method,
  required Uri uri,
  required Map<String, String> requestHeaders,
  Object? requestBody,
  required int statusCode,
  required Map<String, String> responseHeaders,
  Object? responseBody,
  DateTime? sentAt,
}) {
  if (!kDebugMode) return;
  noraLogarte.network(
    request: NetworkRequestLogarteEntry(
      url: _sanitizeUri(uri),
      method: method,
      headers: _sanitizeHeaders(requestHeaders),
      body: _sanitizeBody(requestBody),
      sentAt: sentAt,
    ),
    response: NetworkResponseLogarteEntry(
      statusCode: statusCode,
      headers: {
        for (final entry in responseHeaders.entries) entry.key: '<redacted>',
      },
      body: _sanitizeBody(responseBody),
    ),
    write: false,
  );
}

/// 将 URL 查询参数整体替换为占位符，避免日志泄露凭据或本地路径。
String _sanitizeUri(Uri uri) {
  if (uri.queryParameters.isEmpty) return uri.toString();
  return uri
      .replace(
        queryParameters: {
          for (final key in uri.queryParameters.keys) key: '<redacted>',
        },
      )
      .toString();
}

/// 按键名识别敏感头，命中则替换为占位符。
Map<String, dynamic> _sanitizeHeaders(Map<String, dynamic> headers) => {
  for (final entry in headers.entries)
    entry.key: _isSensitive(entry.key) ? '<redacted>' : entry.value,
};

/// 递归脱敏 Map/Iterable 中的敏感字段，并截断超长字符串正文。
Object? _sanitizeBody(Object? body) {
  if (body is Map) {
    return {
      for (final entry in body.entries)
        entry.key.toString(): _isSensitive(entry.key.toString())
            ? '<redacted>'
            : _sanitizeBody(entry.value),
    };
  }
  if (body is Iterable) return body.map(_sanitizeBody).toList();
  return body is String && body.length > 4096
      ? '${body.substring(0, 4096)}…'
      : body;
}

/// 按字段名匹配 token/cookie/password/secret/api key/authorization/signature 等敏感关键词。
bool _isSensitive(String key) => RegExp(
  r'token|cookie|password|secret|api[_-]?key|authorization|signature',
  caseSensitive: false,
).hasMatch(key);

/// Dio 拦截器：记录每个请求的发起时间，在响应或出错时输出脱敏后的网络日志；
/// extra 中设置 logarteSkip 的请求会被跳过。
class _SanitizedLogarteDioInterceptor extends Interceptor {
  _SanitizedLogarteDioInterceptor(this._logarte);

  final Logarte _logarte;
  final _sentAt = <RequestOptions, DateTime>{};

  /// 记下请求发起时间，用于计算网络日志的发送时刻。
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _sentAt[options] = DateTime.now();
    handler.next(options);
  }

  /// 成功响应后记录脱敏网络日志。
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (response.requestOptions.extra['logarteSkip'] != true) {
      _record(
        response.requestOptions,
        response.statusCode,
        response.data,
        response.headers.map,
      );
    }
    handler.next(response);
  }

  /// 请求失败时同样记录网络日志，无响应体时以异常类型代替状态码。
  @override
  void onError(DioException error, ErrorInterceptorHandler handler) {
    if (error.requestOptions.extra['logarteSkip'] != true) {
      _record(
        error.requestOptions,
        error.response?.statusCode ?? 0,
        error.response?.data ?? error.type.name,
        error.response?.headers.map,
      );
    }
    handler.next(error);
  }

  /// 组装脱敏后的请求/响应条目并写入调试控制台（不落盘）。
  void _record(
    RequestOptions request,
    int? statusCode,
    Object? responseBody,
    Map<String, List<String>>? responseHeaders,
  ) {
    _logarte.network(
      request: NetworkRequestLogarteEntry(
        url: _sanitizeUri(request.uri),
        method: request.method,
        headers: _sanitizeHeaders(request.headers),
        body: _sanitizeBody(request.data),
        sentAt: _sentAt.remove(request),
      ),
      response: NetworkResponseLogarteEntry(
        statusCode: statusCode,
        headers: responseHeaders == null
            ? null
            : {
                for (final entry in responseHeaders.entries)
                  entry.key: '<redacted>',
              },
        body: _sanitizeBody(responseBody),
      ),
      write: false,
    );
  }
}
