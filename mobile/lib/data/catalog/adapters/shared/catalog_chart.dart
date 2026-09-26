import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';

String chartId(String id) {
  if (!id.startsWith('chart-')) schema();
  final value = id.substring(6);
  if (!RegExp(r'^[1-9]\d*$').hasMatch(value)) schema();
  return value;
}

Playlist findChart(CatalogPage<Playlist> charts, String id) {
  for (final item in charts.items) {
    if (item.id == id) return item;
  }
  throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
}

/// Slice only after retaining the complete provider response in the cache.
CatalogPage<T> sliceCatalog<T>(
  CatalogDocument response,
  List<dynamic> rows,
  PageRequest page,
  T Function(Map<String, dynamic>) mapper,
  Object Function(T) key,
) {
  final selected = rows
      .skip((page.page - 1) * page.pageSize)
      .take(page.pageSize)
      .toList();
  final mapped = mapItems(selected, mapper, key);
  return CatalogPage(
    items: mapped.items,
    pageInfo: PageInfo(
      page: page.page,
      pageSize: page.pageSize,
      total: rows.length,
      hasMore: page.page * page.pageSize < rows.length,
      providerRawCount: selected.length,
      providerPageFingerprint: pageFingerprint(selected),
    ),
    fetchedAt: response.fetchedAt,
    stale: response.stale,
    warnings: mapped.warnings,
  );
}
