import 'package:noramusic/domain/models/song_key.dart';

/// 歌单分类项：平台歌单库中的一个分类（如"流行""摇滚"）及其分组与热门标记。
class PlaylistCategory {
  /// 创建一个歌单分类。
  const PlaylistCategory({
    required this.id,
    required this.name,
    this.group = '',
    this.hot = false,
    this.sourceIds = const {},
  });

  /// 不透明的音源标识符；酷我（kw）的标识中包含其摘要路由类型。
  final String id;
  final String name;
  final String group;
  final bool hot;

  /// 发现页可用的各平台分类 ID。聚合同名分类时，以此分发筛选请求。
  final Map<SourceCode, String> sourceIds;
}
