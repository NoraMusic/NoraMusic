import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:noramusic/core/services/service_support.dart';

class MemorySecrets implements SecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

typedef Responder = FutureOr<ResponseBody> Function(RequestOptions request);

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.respond);
  final Responder respond;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) await requestStream.drain<void>();
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody success(dynamic data, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode({'data': data, 'requestId': 'test'}),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
ResponseBody failure(String code, int status) => ResponseBody.fromString(
  jsonEncode({
    'error': {'code': code},
  }),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);
Map<String, dynamic> loginData({
  String user = 'user-1',
  bool expired = false,
}) => {
  'account': {'id': user, 'email': 'test@example.invalid', 'role': 'user'},
  'session': {
    'accessToken': 'fixture-access',
    'refreshToken': 'fixture-refresh',
    'expiresAt': DateTime.now()
        .toUtc()
        .add(Duration(hours: expired ? -1 : 1))
        .toIso8601String(),
  },
};
Map<String, dynamic> playlist({String id = 'local-1', int version = 0}) => {
  'id': id,
  'title': 'Test playlist',
  'version': version,
  'entries': <dynamic>[],
};
