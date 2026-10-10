import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:noramusic/core/debug/logarte_debug.dart';

/// 云服务 HTTP 传输抽象。一起听 / 账号使用独立传输实例，
/// 与平台策略、LX 脚本的网络栈隔离（AGENTS.md 凭据隔离要求）。
abstract interface class CloudHttpTransport {
  /// 发送一次 HTTP 请求；[jsonBody] 非空时按 JSON 编码写入请求体。
  Future<CloudHttpResponse> send(
    Uri url, {
    required String method,
    Map<String, String> headers = const {},
    Object? jsonBody,
    Duration timeout = const Duration(seconds: 15),
  });

  /// 释放底层连接资源。
  void close();
}

/// 云服务的 HTTP 响应：状态码加已完整读取的 UTF-8 响应体。
class CloudHttpResponse {
  /// 以原始 [statusCode] 与已解码文本 [body] 构造响应。
  const CloudHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;

  /// 把响应体解码为 JSON 对象；不是对象时抛 [FormatException]。
  Map<String, dynamic> jsonMap() {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Cloud response is not an object');
    }
    return decoded;
  }
}

/// 传输层失败（DNS、连接、超时）。retryable 恒为 true，
/// 与服务端返回的业务错误（CloudHttpException）区分。
class CloudTransportException implements Exception {
  /// 以可读失败原因 [message] 构造传输异常。
  const CloudTransportException(this.message);

  final String message;

  /// 输出便于日志排查的异常描述。
  @override
  String toString() => 'CloudTransportException($message)';
}

/// 服务端返回的非 2xx 响应，携带统一错误信封里的 code。
class CloudHttpException implements Exception {
  /// 以 HTTP 状态码、错误信封 code、可重试标记与请求 ID 构造业务错误。
  const CloudHttpException({
    required this.status,
    required this.code,
    this.retryable = false,
    this.requestId,
  });

  final int status;
  final String code;
  final bool retryable;
  final String? requestId;

  /// 输出便于日志排查的异常描述（状态码 + 业务错误码）。
  @override
  String toString() => 'CloudHttpException($status $code)';
}

/// 基于 dart:io [HttpClient] 的默认云传输实现；可注入自定义客户端用于测试。
class IoCloudHttpTransport implements CloudHttpTransport {
  /// 使用共享默认客户端，或注入自定义 [client]。
  IoCloudHttpTransport({HttpClient? client}) : _client = client ?? HttpClient();

  final HttpClient _client;

  /// 各阶段（连接、等待响应、读取响应体）分别施加 [timeout]，
  /// 超时统一转为 [CloudTransportException]，并记录网络日志。
  @override
  Future<CloudHttpResponse> send(
    Uri url, {
    required String method,
    Map<String, String> headers = const {},
    Object? jsonBody,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final request = await _client
        .openUrl(method, url)
        .timeout(
          timeout,
          onTimeout: () {
            throw const CloudTransportException('连接云服务器超时');
          },
        );
    headers.forEach(request.headers.set);
    if (jsonBody != null) {
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(jsonBody)));
    }
    final sentAt = DateTime.now();
    final response = await request.close().timeout(
      timeout,
      onTimeout: () => throw const CloudTransportException('云服务器响应超时'),
    );
    final body = await response
        .transform(utf8.decoder)
        .join()
        .timeout(
          timeout,
          onTimeout: () {
            response.detachSocket().then((socket) => socket.destroy());
            throw const CloudTransportException('云服务器响应读取超时');
          },
        );
    final responseHeaders = <String, String>{};
    response.headers.forEach(
      (name, values) => responseHeaders[name] = values.join(', '),
    );
    final result = CloudHttpResponse(response.statusCode, body);
    logarteNetwork(
      method: method,
      uri: url,
      requestHeaders: headers,
      requestBody: jsonBody,
      statusCode: result.statusCode,
      responseHeaders: responseHeaders,
      responseBody: body,
      sentAt: sentAt,
    );
    return result;
  }

  /// 关闭并强制释放底层 [HttpClient]。
  @override
  void close() => _client.close(force: true);
}

/// 解析统一错误信封 `{"error":{"code","message","retryable","requestId"}}`；
/// 非 JSON 或结构不符时退化为 TRANSPORT_ERROR。
CloudHttpException cloudHttpException(int status, String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic> && decoded['error'] is Map) {
      final error = Map<String, dynamic>.from(decoded['error'] as Map);
      return CloudHttpException(
        status: status,
        code: error['code']?.toString() ?? 'UNKNOWN',
        retryable: error['retryable'] == true,
        requestId: error['requestId']?.toString(),
      );
    }
  } on FormatException {
    // 非 JSON 错误体，按传输错误处理。
  }
  return CloudHttpException(status: status, code: 'TRANSPORT_ERROR');
}
