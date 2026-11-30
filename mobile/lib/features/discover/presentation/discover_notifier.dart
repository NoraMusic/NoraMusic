import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/features/settings/presentation/settings_state.dart';

/// 把发现页选择的源换算成目录信息流实际可用的源。
/// 推荐歌单、分类、排行榜等目录接口只由具体平台提供，聚合源（agg）没有该能力，
/// 因此选"全部"时回退到默认平台；默认平台仍是聚合时用 kw 兜底。
String discoveryCatalogSource(String selected, String defaultPlatform) =>
    selected == 'all'
    ? (defaultPlatform == 'agg' ? 'kw' : defaultPlatform)
    : selected;

/// 发现页当前选中的歌单分类，初始为"热门"。
class DiscoverCategoryNotifier extends Notifier<String> {
  @override
  String build() => '热门';

  /// 切换选中的分类。
  void set(String value) => state = value;
}

/// 发现页推荐歌单区是否处于展开（"更多"）状态。
class DiscoverExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  /// 展开/收起切换。
  void toggle() => state = !state;
}

/// 发现页当前信息流数据源，初始跟随设置中的默认平台。
class DiscoverSourceNotifier extends Notifier<String> {
  @override
  String build() {
    if (isIOS) return 'demo';
    final platform = ref.watch(
      settingsProvider.select((settings) => settings.defaultPlatform),
    );
    return platform == 'agg' ? 'all' : platform;
  }

  /// 切换数据源；聚合平台在界面层表现为"全部"。
  void set(String value) => state = value;
}

/// 发现页分类选择的全局 provider。
final discoverCategoryProvider =
    NotifierProvider<DiscoverCategoryNotifier, String>(
      DiscoverCategoryNotifier.new,
    );

/// 发现页推荐歌单展开状态的全局 provider。
final discoverExpandedProvider =
    NotifierProvider<DiscoverExpandedNotifier, bool>(
      DiscoverExpandedNotifier.new,
    );

/// 发现页数据源选择的全局 provider。
final discoverSourceProvider = NotifierProvider<DiscoverSourceNotifier, String>(
  DiscoverSourceNotifier.new,
);
