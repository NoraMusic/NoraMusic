import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/core/debug/logarte_debug.dart';

/// Shared by conditional/unconditional attempts. Cache validation cannot reset it.
final class HttpAttemptBudget {
  int _used = 0;
  bool get exhausted => _used >= 3;
  void take() {
    if (exhausted) throw requestFailure('CatalogUnavailable');
    _used++;
  }
}

/// Credentials and Dio instances are isolated from script and cloud clients.
final class CatalogHttpClient {
  CatalogHttpClient({
    required this.scheduler,
    required Set<String> allowedHosts,
    Dio? dio,
    int Function()? jitterMs,
    this.attemptTimeout = const Duration(seconds: 4),
  }) : allowedHosts = Set.unmodifiable(allowedHosts),
       _dio = dio ?? Dio(BaseOptions(connectTimeout: attemptTimeout)),
       _jitterMs = jitterMs ?? (() => Random.secure().nextInt(501)) {
    if (dio == null) attachLogarteDio(_dio);
  }

  final PlatformRequestScheduler scheduler;
  final Set<String> allowedHosts;
  final Dio _dio;
  final int Function() _jitterMs;
  final Duration attemptTimeout;

  Future<CacheResponse> get(
    Uri uri, {
    required String platform,
    required RequestScope scope,
    required HttpAttemptBudget attempts,
    Map<String, String> headers = const {},
    RequestPriority? priority,
    String Function(Uint8List)? decodeBody,
    bool followRedirects = true,
  }) => read(
    uri,
    platform: platform,
    scope: scope,
    attempts: attempts,
    headers: headers,
    priority: priority,
    decodeBody: decodeBody,
    followRedirects: followRedirects,
  );

  /// POST is only used for idempotent catalog queries, never mutations.
  Future<CacheResponse> read(
    Uri uri, {
    required String platform,
    required RequestScope scope,
    required HttpAttemptBudget attempts,
    Map<String, String> headers = const {},
    Map<String, String>? form,
    Map<String, Object?>? jsonBody,
    RequestPriority? priority,
    String Function(Uint8List)? decodeBody,
    bool followRedirects = true,
  }) async {
    if (form != null && jsonBody != null) {
      throw ArgumentError('Choose one catalog body encoding');
    }
    final hasBody = form != null || jsonBody != null;
    final lifetime = RequestLifetime(scope)..check();
    final cancel = CancelToken();
    final stop = Completer<void>();
    final subscription = scope.cancellation.whenCancelled.then((_) {
      if (!stop.isCompleted) cancel.cancel();
    });
    // Keep the cancellation listener attached until the entire read completes.
    unawaited(subscription);
    final timer = Timer(lifetime.deadline.remaining, () => cancel.cancel());
    var current = uri;
    var redirects = 0;
    var retries = 0;
    try {
      while (true) {
        lifetime.check();
        _validate(current);
        attempts.take();
        final ticket = await scheduler.acquire(
          platform: platform,
          uri: current,
          scope: RequestScope(
            requestId: scope.requestId,
            generation: scope.generation,
            deadline: DateTime.now().toUtc().add(lifetime.deadline.remaining),
            cancellation: scope.cancellation,
          ),
          priority: priority ?? scope.priority,
          lane:
              (priority ?? scope.priority).index >=
                  RequestPriority.metadata.index
              ? RequestBudgetLane.background
              : RequestBudgetLane.music,
        );
        Duration? retryDelay;
        try {
          lifetime.check();
          final networkStartedAt = DateTime.now();
          final response = await lifetime.wait(
            _dio.requestUri<ResponseBody>(
              current,
              data: jsonBody ?? form,
              cancelToken: cancel,
              options: Options(
                method: hasBody ? 'POST' : 'GET',
                contentType: jsonBody != null
                    ? Headers.jsonContentType
                    : form != null
                    ? Headers.formUrlEncodedContentType
                    : null,
                responseType: ResponseType.stream,
                followRedirects: false,
                validateStatus: (status) => status != null,
                sendTimeout: attemptTimeout < lifetime.deadline.remaining
                    ? attemptTimeout
                    : lifetime.deadline.remaining,
                receiveTimeout: attemptTimeout < lifetime.deadline.remaining
                    ? attemptTimeout
                    : lifetime.deadline.remaining,
                headers: headers,
                extra: const {'logarteSkip': true},
              ),
            ),
          );
          final status = response.statusCode ?? 0;
          final metadata = {
            for (final e in response.headers.map.entries)
              e.key.toLowerCase(): e.value.join(', '),
          };
          if ({301, 302, 303, 307, 308}.contains(status)) {
            await response.data?.stream.listen((_) {}).cancel();
            final location = metadata['location'];
            if (location == null || ++redirects > 2) {
              throw requestFailure('AccessRestricted');
            }
            final destination = current.resolve(location);
            if (hasBody &&
                (!{307, 308}.contains(status) ||
                    destination.origin != current.origin)) {
              throw requestFailure('AccessRestricted');
            }
            _validate(destination);
            if (!followRedirects) {
              return CacheResponse(status: status, headers: metadata);
            }
            current = destination;
            continue;
          }
          if (status == 429) {
            await response.data?.stream.listen((_) {}).cancel();
            final duration = retryAfter(
              metadata['retry-after'],
              DateTime.now(),
            );
            await scheduler.coolDown(
              platform: platform,
              uri: current,
              duration: duration,
            );
            // A rate-limit response is already an explicit server decision
            // to defer this request. Waiting and issuing the same request
            // again can outlive the caller's scope (especially behind a
            // shared cache refresh) and obscures the actionable error.
            throw requestFailure('RateLimited');
          } else if ({500, 502, 503, 504}.contains(status) &&
              !attempts.exhausted) {
            await response.data?.stream.listen((_) {}).cancel();
            retryDelay = _backoff(retries++);
          } else {
            if (status == 401 || status == 403) {
              await response.data?.stream.listen((_) {}).cancel();
              throw requestFailure('AccessRestricted');
            }
            if (status != 200 && status != 304) {
              await response.data?.stream.listen((_) {}).cancel();
              throw requestFailure('CatalogUnavailable');
            }
            final bytes = BytesBuilder(copy: false);
            await lifetime.wait(() async {
              final stream = response.data?.stream;
              if (stream == null) return;
              await for (final chunk in stream) {
                lifetime.check();
                if (bytes.length + chunk.length > 8 * 1024 * 1024) {
                  cancel.cancel();
                  throw requestFailure('CatalogSchemaChanged');
                }
                bytes.add(chunk);
              }
            }());
            lifetime.check();
            final body = status == 304
                ? null
                : (decodeBody ?? _decode)(bytes.takeBytes());
            lifetime.check();
            logarteNetwork(
              method: hasBody ? 'POST' : 'GET',
              uri: current,
              requestHeaders: headers,
              requestBody: jsonBody ?? form,
              statusCode: status,
              responseHeaders: metadata,
              responseBody: decodeBody == null ? body : '[binary response]',
              sentAt: networkStartedAt,
            );
            return CacheResponse(status: status, headers: metadata, body: body);
          }
        } on DioException catch (error) {
          lifetime.check();
          if (!{
                DioExceptionType.connectionError,
                DioExceptionType.connectionTimeout,
                DioExceptionType.receiveTimeout,
                DioExceptionType.sendTimeout,
              }.contains(error.type) ||
              attempts.exhausted) {
            throw requestFailure(
              {
                    DioExceptionType.connectionTimeout,
                    DioExceptionType.receiveTimeout,
                    DioExceptionType.sendTimeout,
                  }.contains(error.type)
                  ? 'SourceTimeout'
                  : 'CatalogUnavailable',
            );
          }
          retryDelay = _backoff(retries++);
        } catch (_) {
          // Stop the underlying socket before releasing ownership.
          cancel.cancel();
          rethrow;
        } finally {
          await ticket.release();
        }
        if (retryDelay >= lifetime.deadline.remaining) {
          throw requestFailure('SourceTimeout');
        }
        await lifetime.wait(Future<void>.delayed(retryDelay));
      }
    } finally {
      stop.complete();
      timer.cancel();
      cancel.cancel();
    }
  }

  Duration _backoff(int retry) =>
      Duration(milliseconds: (retry == 0 ? 1000 : 2000) + _jitterMs());

  String _decode(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw requestFailure('CatalogSchemaChanged');
    }
  }

  void _validate(Uri uri) {
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        uri.port != (uri.scheme == 'https' ? 443 : 80) ||
        !allowedHosts.contains(uri.host.toLowerCase())) {
      throw requestFailure('AccessRestricted');
    }
  }

  void close() => _dio.close(force: true);

  static Duration retryAfter(String? value, DateTime now) {
    final seconds = int.tryParse(value ?? '');
    if (seconds != null) return Duration(seconds: seconds.clamp(0, 86400));
    try {
      if (value != null) {
        return Duration(
          milliseconds: HttpDate.parse(value)
              .difference(now.toUtc())
              .inMilliseconds
              .clamp(0, 86400000),
        );
      }
    } on HttpException {
      // HttpDate reports invalid wire dates as HttpException.
    } on FormatException {
      // Malformed or absent Retry-After uses the documented host cooldown.
    }
    return const Duration(seconds: 60);
  }
}
