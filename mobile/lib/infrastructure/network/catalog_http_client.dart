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

/// 条件请求与非条件请求共享同一份请求预算，缓存校验不会重置它。
final class HttpAttemptBudget {
  int _used = 0;
  /// 预算是否已用尽（上限 3 次尝试）。
  bool get exhausted => _used >= 3;
  /// 占用一次请求预算；已用尽时直接判定目录不可用，阻止无限重试。
  void take() {
    if (exhausted) throw requestFailure('CatalogUnavailable');
    _used++;
  }
}

/// 目录请求的专用客户端：凭据与 Dio 实例都和音源脚本、云服务客户端隔离。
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
  /// 重试随机抖动，错开并发实例的退避节奏，避免同步重击同一主机。
  final int Function() _jitterMs;
  /// 单次尝试的发送/接收超时上限，与请求生命周期取较小者生效。
  final Duration attemptTimeout;

  /// GET 便捷入口，行为与 [read] 完全一致。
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

  /// POST 仅用于幂等的目录查询，绝不用于写操作。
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
    // 取消监听要一直挂到整个读取流程结束，中途不解除。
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
            // 429 已是服务端明确要求延后处理本请求；就地等待后重发同一条
            // 请求可能超出调用方的 scope 生命周期（尤其在共享缓存刷新时），
            // 还会掩盖真正可操作的错误。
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
          // 先掐断底层 socket，再释放调度配额，避免无主连接继续占带宽。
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

  /// 重试退避：首次 1s、其后 2s，再加随机抖动，避免并发实例同步重试。
  Duration _backoff(int retry) =>
      Duration(milliseconds: (retry == 0 ? 1000 : 2000) + _jitterMs());

  /// 默认按 UTF-8 解码；解不出文本说明响应不是目录 JSON，视为结构变更。
  String _decode(Uint8List bytes) {
    try {
      return utf8.decode(bytes);
    } on FormatException {
      throw requestFailure('CatalogSchemaChanged');
    }
  }

  /// 每次发起前复核目标：仅允许白名单主机的标准端口 http(s)，拒绝 userinfo，
  /// 防止脚本给出畸形 URL 绕过 host 校验（SSRF）。
  void _validate(Uri uri) {
    if (!{'http', 'https'}.contains(uri.scheme) ||
        uri.userInfo.isNotEmpty ||
        uri.port != (uri.scheme == 'https' ? 443 : 80) ||
        !allowedHosts.contains(uri.host.toLowerCase())) {
      throw requestFailure('AccessRestricted');
    }
  }

  /// 释放本客户端独占的 Dio 连接池，强制断开在途请求。
  void close() => _dio.close(force: true);

  /// 解析 Retry-After 头（秒数或 HTTP 日期），统一钳制在 0 到 24 小时内。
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
      // HttpDate 对格式非法的 HTTP 日期抛 HttpException。
    } on FormatException {
      // Retry-After 缺失或格式非法时，使用文档约定的主机默认冷却时长。
    }
    return const Duration(seconds: 60);
  }
}
