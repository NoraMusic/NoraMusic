import 'package:noramusic/data/catalog/adapters/shared/catalog_json.dart';
import 'package:noramusic/data/catalog/adapters/shared/catalog_transport.dart';
import 'package:noramusic/domain/models/app_error.dart';
import 'package:noramusic/domain/models/catalog.dart';

/// 从 `chart-<数字>` 形式的榜单资源 id 中取出平台侧榜单数字 id，格式非法视为 schema 变化。
String chartId(String id) {
  if (!id.startsWith('chart-')) schema();
  final value = id.substring(6);
  if (!RegExp(r'^[1-9]\d*$').hasMatch(value)) schema();
  return value;
}

/// 在已缓存的榜单页中按 id 查找单个榜单歌单，找不到抛"未找到"。
Playlist findChart(CatalogPage<Playlist> charts, String id) {
  for (final item in charts.items) {
    if (item.id == id) return item;
  }
  throw catalogFailure(ErrorCodes.trackNotFound, '未找到该榜单');
}

/// 先保留平台完整响应入缓存，再按页请求切出当前页，保证翻页指纹基于全量行。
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
