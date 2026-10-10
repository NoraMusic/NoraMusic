import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/agent/application/agent_tools.dart';
import 'package:noramusic/features/settings/presentation/settings_kit.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 能力介绍页 - 展示实际下发给已配置助手模型的工具体系
///
/// 列表直接由 [AgentToolRegistry.definitions] 生成，保证页面与
/// 模型可用能力不会脱节；从设置入口进入，帮助用户了解助手能做什么。
class AgentCapabilitiesPage extends ConsumerWidget {
  /// 创建能力介绍页。
  const AgentCapabilitiesPage({super.key});

  /// 读取工具注册表，按分类分组渲染能力清单。
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final definitions = ref.read(agentToolRegistryProvider).definitions;
    final groups = <String, List<_AgentCapability>>{};
    for (final definition in definitions) {
      final name = definition['name'];
      if (name is! String || name.trim().isEmpty) continue;
      final description = definition['description'];
      final capability = _AgentCapability(
        name: name,
        title: _titleFor(name),
        description: description is String && description.trim().isNotEmpty
            ? description
            : '可由 Nora Agent 调用',
        category: _categoryFor(name),
      );
      groups.putIfAbsent(capability.category, () => []).add(capability);
    }

    return SubPageScaffold(
      title: 'Agent 能力',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '当前 Agent 可调用 ${definitions.length} 项工具。能力会随应用版本更新。',
            style: TextStyle(
              color: NoraTokens.of(context).colors.textSecondary,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          for (final entry in groups.entries) ...[
            _CapabilitySection(title: entry.key, capabilities: entry.value),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }
}

/// 单条能力介绍的数据：工具名、展示标题、描述与所属分类。
class _AgentCapability {
  /// 创建一条能力介绍数据。
  const _AgentCapability({
    required this.name,
    required this.title,
    required this.description,
    required this.category,
  });

  final String name;
  final String title;
  final String description;
  final String category;
}

/// 能力介绍的一个分类分组：分组标题 + 能力卡片列表。
class _CapabilitySection extends StatelessWidget {
  /// 创建一个分类分组。
  const _CapabilitySection({required this.title, required this.capabilities});

  /// 分组标题（如"播放与队列"）。
  final String title;
  /// 该分组下的能力条目。
  final List<_AgentCapability> capabilities;

  /// 渲染分组标题与用分隔线区隔的能力条目列表。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: tokens.colors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        PanelCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (var index = 0; index < capabilities.length; index++) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    indent: 64,
                    endIndent: 16,
                    color: tokens.colors.hairline,
                  ),
                _CapabilityTile(capability: capabilities[index]),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 单个工具能力条目：图标 + 中文标题 + 描述。
class _CapabilityTile extends StatelessWidget {
  /// 创建一条能力条目。
  const _CapabilityTile({required this.capability});

  /// 要展示的能力数据。
  final _AgentCapability capability;

  /// 渲染能力条目的列表项布局。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      minLeadingWidth: 0,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: tokens.colors.accentSubtle,
          borderRadius: BorderRadius.circular(tokens.shape.md),
        ),
        child: Icon(
          _iconFor(capability.name),
          size: 19,
          color: tokens.colors.accent,
        ),
      ),
      title: Text(
        capability.title,
        style: TextStyle(
          color: tokens.colors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          capability.description,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tokens.colors.textSecondary,
            fontSize: 12,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

/// 把工具名映射到能力介绍页的分类分组；未收录的归入"歌曲搜索"。
String _categoryFor(String name) => switch (name) {
  'play_song' ||
  'play_artist' ||
  'play_track' ||
  'play_playlist' ||
  'play_album' ||
  'play_chart' ||
  'play_category' ||
  'play_library' ||
  'enqueue_track' ||
  'pause_playback' ||
  'resume_playback' ||
  'next_track' ||
  'previous_track' => '播放与队列',
  'favorite_song' ||
  'favorite_playlist' ||
  'create_playlist' ||
  'add_track_to_playlist' ||
  'add_current_to_playlist' ||
  'list_playlists' ||
  'list_library' ||
  'import_playlist' => '音乐库',
  'set_playback_mode' ||
  'seek_playback' ||
  'set_volume' ||
  'set_sleep_timer' ||
  'get_current_playback' => '播放控制',
  'show_current_lyrics' ||
  'read_current_lyrics' ||
  'find_song_by_lyrics' ||
  'find_similar_tracks' => '歌词与发现',
  _ => '歌曲搜索',
};

/// 把工具名映射为中文展示标题；未收录时回退原始工具名。
String _titleFor(String name) => switch (name) {
  'play_song' => '播放歌曲',
  'play_artist' => '播放歌手歌曲',
  'favorite_song' => '收藏歌曲',
  'add_current_to_playlist' => '当前歌曲加入歌单',
  'play_playlist' => '播放歌单',
  'set_playback_mode' => '设置播放模式',
  'seek_playback' => '调整播放进度',
  'set_volume' => '调整音量',
  'set_sleep_timer' => '设置睡眠定时器',
  'show_current_lyrics' => '查看当前歌词',
  'read_current_lyrics' => '朗读当前歌词',
  'play_chart' => '播放榜单',
  'play_category' => '播放分类推荐',
  'favorite_playlist' => '收藏歌单',
  'play_album' => '播放专辑',
  'discover_playlists' => '发现歌单',
  'find_song_by_lyrics' => '按歌词找歌',
  'find_similar_tracks' => '查找相似歌曲',
  'search_tracks' => '搜索歌曲',
  'get_current_playback' => '读取当前播放',
  'list_playlists' => '列出本地歌单',
  'list_library' => '读取音乐库',
  'play_library' => '播放音乐库内容',
  'import_playlist' => '导入外部歌单',
  'play_track' => '播放候选歌曲',
  'enqueue_track' => '加入播放队列',
  'pause_playback' => '暂停播放',
  'resume_playback' => '继续播放',
  'next_track' => '下一首',
  'previous_track' => '上一首',
  'create_playlist' => '创建本地歌单',
  'add_track_to_playlist' => '歌曲加入歌单',
  _ => name,
};

/// 为工具挑选语义接近的展示图标；未收录时使用默认 sparkle 图标。
IconData _iconFor(String name) => switch (name) {
  'favorite_song' || 'favorite_playlist' => Icons.favorite_border_rounded,
  'list_library' || 'list_playlists' => Icons.library_music_outlined,
  'import_playlist' => Icons.file_download_outlined,
  'show_current_lyrics' ||
  'read_current_lyrics' ||
  'find_song_by_lyrics' => Icons.lyrics_outlined,
  'set_volume' => Icons.volume_up_outlined,
  'set_sleep_timer' => Icons.bedtime_outlined,
  'set_playback_mode' => Icons.shuffle_rounded,
  'pause_playback' => Icons.pause_circle_outline_rounded,
  'resume_playback' => Icons.play_circle_outline_rounded,
  'next_track' => Icons.skip_next_rounded,
  'previous_track' => Icons.skip_previous_rounded,
  'create_playlist' ||
  'add_track_to_playlist' ||
  'add_current_to_playlist' => Icons.playlist_add_rounded,
  _ => Icons.auto_awesome_rounded,
};
