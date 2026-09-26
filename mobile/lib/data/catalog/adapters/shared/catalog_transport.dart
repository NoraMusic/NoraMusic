import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/request_scope.dart';
import 'package:noramusic/domain/repositories/platform_cache_repository.dart';
import 'package:noramusic/domain/services/platform_request_scheduler.dart';
import 'package:noramusic/infrastructure/network/catalog_http_client.dart';

final class CatalogDocument {
  const CatalogDocument(
    this.value,
    this.fetchedAt,
    this.stale, {
    this.cacheKey,
    this.expiresAt,
    this.etag,
  });
  final Object? value;
  final DateTime fetchedAt;
  final bool stale;
  final String? cacheKey;
  final DateTime? expiresAt;
  final String? etag;
}

abstract interface class CatalogTransport {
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

final class CachedCatalogTransport implements CatalogTransport {
  CachedCatalogTransport({
    required this.platform,
    required this.http,
    required this.cache,
    this.headers = const {},
    this.version = '1',
  });
  final String platform;
  final CatalogHttpClient http;
  final PlatformCacheRepository cache;
  final Map<String, String> headers;
  final String version;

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
        ),
      );
    } on CatalogException catch (error) {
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
