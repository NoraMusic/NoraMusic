/// 歌单分类项：平台歌单库中的一个分类（如"流行""摇滚"）及其分组与热门标记。
class PlaylistCategory {
  /// 创建一个歌单分类。
  const PlaylistCategory({
    required this.id,
    required this.name,
    this.group = '',
    this.hot = false,
  });

  /// 不透明的音源标识符；酷我（kw）的标识中包含其摘要路由类型。
  final String id;
  final String name;
  final String group;
  final bool hot;
}
