import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:logarte/logarte.dart';

final Logarte noraLogarte = Logarte(
  ignorePassword: true,
  disableDebugConsoleLogs: true,
);

void attachLogarteDio(Dio dio) {
  if (kDebugMode) {
    dio.interceptors.add(_SanitizedLogarteDioInterceptor(noraLogarte));
  }
}

void logarteMessage(String message) {
  if (kDebugMode) noraLogarte.log(message, write: false);
}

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

Map<String, dynamic> _sanitizeHeaders(Map<String, dynamic> headers) => {
  for (final entry in headers.entries)
    entry.key: _isSensitive(entry.key) ? '<redacted>' : entry.value,
};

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

bool _isSensitive(String key) => RegExp(
  r'token|cookie|password|secret|api[_-]?key|authorization|signature',
  caseSensitive: false,
).hasMatch(key);

class _SanitizedLogarteDioInterceptor extends Interceptor {
  _SanitizedLogarteDioInterceptor(this._logarte);

  final Logarte _logarte;
  final _sentAt = <RequestOptions, DateTime>{};

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    _sentAt[options] = DateTime.now();
    handler.next(options);
  }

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
