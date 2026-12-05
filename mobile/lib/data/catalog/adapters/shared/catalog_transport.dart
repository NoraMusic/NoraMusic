import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

/// 一次目录请求的解析结果：解码后的响应体、抓取时间、是否降级自过期缓存，
/// 以及回填缓存所需的 key/过期时间/ETag。
final class CatalogDocument {
  /// 由传输层在命中缓存或回源后构造。
  const CatalogDocument(
    this.value,
    this.fetchedAt,
    this.stale, {
    this.cacheKey,
    this.expiresAt,
    this.etag,
  });
  /// 经 decode 解析后的响应内容（通常是 JSON 结构）。
  final Object? value;
  /// 内容实际抓取时间，用于上层展示与缓存判断。
  final DateTime fetchedAt;
  /// true 表示网络失败后降级返回了已过期的缓存内容。
  final bool stale;
  /// 对应缓存条目 key，供调用方回填或失效。
  final String? cacheKey;
  /// 缓存过期时间。
  final DateTime? expiresAt;
  /// 服务端 ETag，用于条件请求。
  final String? etag;
}

/// 目录数据统一传输抽象：所有平台适配器经它发起 GET/POST 并拿到已校验的文档。
abstract interface class CatalogTransport {
  /// 请求 uri；validate 在解码后校验结构（失败应抛异常以驱动缓存降级判断），
  /// resource 为缓存资源类型，decode 自定义解码，form/jsonBody 存在时改为 POST。
  Future<CatalogDocument> get(
    Uri uri, {
    required RequestScope scope,
    required void Function(Object?) validate,
    String resource = 'json',
    Object? Function(String)? decode,
    Map<String, String>? form,
    Map<String, Object?>? jsonBody,
  });
}

/// 平台缓存 + 限流 HTTP 组合的传输实现：命中缓存直接返回，回源失败时降级读过期缓存。
final class CachedCatalogTransport implements CatalogTransport {
  /// 绑定平台名、HTTP 客户端、缓存仓库；headers 参与缓存 vary 指纹，version 用于缓存版本演进。
  CachedCatalogTransport({
    required this.platform,
    required this.http,
    required this.cache,
    this.headers = const {},
    this.version = '1',
    this.decodeBody,
  });
  /// 平台码，用于缓存隔离与请求调度分桶。
  final String platform;
  /// 受域名白名单与限流约束的 HTTP 客户端。
  final CatalogHttpClient http;
  /// 平台目录缓存仓库。
  final PlatformCacheRepository cache;
  /// 附加请求头（如 Referer/Cookie），同时纳入缓存 vary 指纹。
  final Map<String, String> headers;
  /// 缓存版本号，解析逻辑升级时递增以使旧缓存失效。
  final String version;

  /// 按平台提取可缓存的目录响应，避免把音频地址等非目录字段落盘。
  final String Function(Uint8List)? decodeBody;

  /// 先按 URL+参数+请求头指纹查缓存，未命中则回源；
  /// 网络类失败时等待缓存状态并把过期内容降级返回（stale=true），
  /// 取消/风控/schema 变化等不可降级错误直接抛出。
  @override
  Future<CatalogDocument> get(
    Uri uri, {
    required RequestScope scope,
    required void Function(Object?) validate,
    String resource = 'json',
    Object? Function(String)? decode,
    Map<String, String>? form,
    Map<String, Object?>? jsonBody,
  }) async {
    final parser = decode ?? jsonDecode;
    // 供缓存层在写入/读取前校验内容：把解析异常归一为 schema 变化，避免坏响应入缓存。
    void check(String body) {
      try {
        validate(parser(body));
      } on FormatException {
        schema();
      }
    }

    final identity = CacheIdentity(
      platform: platform,
      adapterVersion: version,
      resourceType: resource,
      parameters: {
        'scheme': uri.scheme,
        'host': uri.host,
        'path': uri.path,
        'query': uri.queryParametersAll,
        'method': form == null && jsonBody == null ? 'GET' : 'POST',
        'form': ?form,
        'jsonBody': ?jsonBody,
      },
      varyFingerprint: sha256
          .convert(
            utf8.encode(
              jsonEncode({
                for (final key in headers.keys.toList()..sort())
                  key: headers[key],
              }),
            ),
          )
          .toString(),
    );
    final attempts = HttpAttemptBudget();
    var stale = false;
    late CacheSnapshot result;
    try {
      result = await cache.get(
        identity,
        scope: scope,
        forceRefresh: scope.forceRefresh,
        validate: check,
        load: (conditional, shared) => http.read(
          uri,
          platform: platform,
          scope: shared,
          attempts: attempts,
          form: form,
          jsonBody: jsonBody,
          headers: {'accept': 'application/json', ...headers, ...conditional},
          decodeBody: decodeBody,
        ),
      );
    } on CatalogException catch (error) {
      // 取消、风控、schema 变化、限流、翻页停滞这类错误即使降级到旧缓存也无意义，直接上抛。
      if ({
        'Cancelled',
        ErrorCodes.accessRestricted,
        ErrorCodes.catalogSchemaChanged,
        ErrorCodes.rateLimited,
        ErrorCodes.paginationStalled,
      }.contains(error.error.code)) {
        rethrow;
      }
      result = await RequestLifetime(scope)
          .wait(cache.watchCacheState(cache.keyFor(identity)).first);
      if (result.entry == null) rethrow;
      check(result.entry!.body);
      stale = true;
    }
    final entry = result.entry;
    if (entry == null) throw requestFailure(ErrorCodes.catalogUnavailable);
    return CatalogDocument(
      parser(entry.body),
      entry.fetchedAt,
      stale,
      cacheKey: entry.key,
      expiresAt: entry.expiresAt,
      etag: entry.headers['etag'],
    );
  }
}
