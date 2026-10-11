import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/together/application/room_hub.dart';

/// 房间局部主题：让房间控件沿用 Nora 设计 token，保持风格一致。
class RoomAppearance extends StatelessWidget {
  /// 用房间主题样式包裹 [child]。
  const RoomAppearance({super.key, required this.child});

  /// 被包裹的子内容。
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final theme = Theme.of(context);
    final surface = Color.alphaBlend(
      tokens.colors.surfaceVariant,
      tokens.colors.surface,
    );
    return Theme(
      data: theme.copyWith(
        scaffoldBackgroundColor: tokens.colors.surface,
        colorScheme: theme.colorScheme.copyWith(
          primary: tokens.colors.accent,
          onPrimary: Colors.white,
          surface: tokens.colors.surface,
          onSurface: tokens.colors.textPrimary,
          onSurfaceVariant: tokens.colors.textSecondary,
          outline: tokens.colors.hairline,
        ),
        appBarTheme: theme.appBarTheme.copyWith(
          centerTitle: true,
          titleTextStyle: theme.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: tokens.colors.textPrimary,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: tokens.shape.rMd,
            borderSide: BorderSide(color: tokens.colors.hairline),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: tokens.shape.rMd,
            borderSide: BorderSide(color: tokens.colors.hairline),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: tokens.shape.rMd,
            borderSide: BorderSide(color: tokens.colors.accent),
          ),
        ),
        tabBarTheme: TabBarThemeData(
          labelColor: tokens.colors.accent,
          unselectedLabelColor: tokens.colors.textSecondary,
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(fontSize: 13),
          indicatorColor: tokens.colors.accent,
          dividerColor: tokens.colors.hairline,
        ),
      ),
      child: child,
    );
  }
}

/// 房间封面缩略图：加载失败或无 URL 时显示专辑占位图标。
class RoomArtwork extends StatelessWidget {
  /// 创建边长为 [size] 的封面，[url] 为封面图片地址。
  const RoomArtwork({super.key, this.url, this.size = 72});

  /// 封面图片 URL，可为空。
  final String? url;

  /// 封面边长（逻辑像素）。
  final double size;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final fallback = ColoredBox(
      color: Color.alphaBlend(
        tokens.colors.accent.withValues(alpha: .12),
        tokens.colors.surface,
      ),
      child: Center(
        child: Icon(
          Icons.album_outlined,
          size: size * .48,
          color: tokens.colors.accent,
        ),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: tokens.shape.rMd,
        child: url == null
            ? fallback
            : Image.network(
                roomArtworkUrl(url!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

/// 一起听封面统一升级为 HTTPS，兼容网易和酷我接口返回的 HTTP 图片地址。
/// Android 默认会拦截明文图片请求，导致搜索结果和房间队列只显示占位图。
String roomArtworkUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || uri.host.isEmpty) return value;
  return uri.scheme.toLowerCase() == 'http'
      ? uri.replace(scheme: 'https').toString()
      : value;
}

/// 房间类型选择器：在双人亲密房与多人房之间切换，窄容器时纵向排列。
class RoomTypeSelector extends StatelessWidget {
  /// 创建房型选择器，[duo] 为当前是否选中双人房，[onChanged] 为空时不可交互。
  const RoomTypeSelector({
    super.key,
    required this.duo,
    required this.onChanged,
  });

  /// 当前选中的是否为双人房。
  final bool duo;

  /// 选择房型时的回调，参数为是否双人房。
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final vertical = constraints.maxWidth < 280;
      final choices = [
        _type(context, true, '双人亲密房', '最多 2 人', Icons.favorite_rounded),
        _type(context, false, '多人房', '最多 32 人', Icons.groups_rounded),
      ];
      if (vertical) {
        return Column(
          children: [choices.first, const SizedBox(height: 10), choices.last],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: choices.first),
            const SizedBox(width: 10),
            Expanded(child: choices.last),
          ],
        ),
      );
    },
  );

  /// 构建单个房型选项卡片，含选中态描边、渐变图标与无障碍语义。
  Widget _type(
    BuildContext context,
    bool value,
    String title,
    String capacity,
    IconData icon,
  ) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final selected = duo == value;
    final colors = value
        ? const [Color(0xFFDB2777), Color(0xFFE34860)]
        : [tokens.colors.accent, tokens.colors.accent];
    return Semantics(
      label: '$title，$capacity',
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onChanged != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey(value ? 'room-type-duo' : 'room-type-multi'),
          borderRadius: tokens.shape.rMd,
          onTap: onChanged == null ? null : () => onChanged!(value),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected
                  ? tokens.colors.accent.withValues(alpha: .08)
                  : tokens.colors.surface,
              borderRadius: tokens.shape.rMd,
              border: Border.all(
                color: selected ? tokens.colors.accent : tokens.colors.hairline,
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: colors),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, size: 20, color: Colors.white),
                    ),
                    const Spacer(),
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 20,
                      color: selected
                          ? tokens.colors.accent
                          : tokens.colors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  capacity,
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 房间表单区域标题行，右侧可挂操作控件。
class RoomFieldHeading extends StatelessWidget {
  /// 创建标题为 [title] 的区域标题，[trailing] 为可选的尾部控件。
  const RoomFieldHeading(this.title, {super.key, this.trailing});

  /// 标题文字。
  final String title;

  /// 标题行右侧的可选控件。
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// 房间当前播放卡片：展示曲目信息、进度条，并提供播放控制与收藏入口。
class RoomNowPlaying extends StatelessWidget {
  /// 创建当前播放卡片；回调为空时对应操作按钮不可用。
  const RoomNowPlaying({
    super.key,
    required this.title,
    required this.artist,
    this.coverUrl,
    required this.playing,
    required this.positionMs,
    required this.durationMs,
    required this.status,
    this.onPrevious,
    this.onNext,
    this.onPlay,
    this.onSeek,
    this.isFavorite = false,
    this.onToggleFavorite,
  });
  final String title;
  final String artist;
  final String? coverUrl;
  final bool playing;
  final int positionMs;
  final int durationMs;
  final Widget status;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPlay;
  final ValueChanged<double>? onSeek;
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;

  /// 把毫秒格式化为 mm:ss。
  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Container(
      key: const ValueKey('room-now-playing'),
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(tokens.colors.surface, tokens.colors.surface),
        border: Border.all(color: tokens.colors.hairline),
        borderRadius: tokens.shape.rLg,
      ),
      child: Column(
        children: [
          Row(
            children: [
              RoomArtwork(url: coverUrl),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: tokens.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onToggleFavorite != null)
                IconButton(
                  tooltip: isFavorite ? '取消收藏' : '收藏',
                  onPressed: onToggleFavorite,
                  icon: Icon(
                    isFavorite ? Icons.favorite : Icons.favorite_border,
                    color: isFavorite
                        ? tokens.colors.favorite
                        : tokens.colors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          status,
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: positionMs
                  .clamp(0, durationMs > 0 ? durationMs : 1)
                  .toDouble(),
              max: durationMs > 0 ? durationMs.toDouble() : 1,
              onChanged: onSeek == null ? null : (_) {},
              onChangeEnd: onSeek,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _time(positionMs.clamp(0, durationMs)),
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.colors.textSecondary,
                ),
              ),
              Text(
                _time(durationMs),
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: '上一首',
                onPressed: onPrevious,
                icon: const Icon(Icons.skip_previous_rounded),
              ),
              const SizedBox(width: 18),
              SizedBox.square(
                dimension: 54,
                child: IconButton.filled(
                  tooltip: playing ? '暂停' : '播放',
                  onPressed: onPlay,
                  iconSize: 28,
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                ),
              ),
              const SizedBox(width: 18),
              IconButton(
                tooltip: '下一首',
                onPressed: onNext,
                icon: const Icon(Icons.skip_next_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 房间成员横向头像条：显示成员首字母头像与角色，房主带星标。
class RoomMemberStrip extends StatelessWidget {
  /// 创建成员条，[members] 为房间成员视图列表。
  const RoomMemberStrip({super.key, required this.members});

  /// 房间成员列表。
  final List<RoomMemberView> members;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '成员',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                '${members.length} 位成员',
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final member in members)
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: SizedBox(
                      width: 60,
                      child: Column(
                        children: [
                          Tooltip(
                            message: '${member.name} · ${member.role}',
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: member.color,
                                  foregroundColor: Colors.white,
                                  child: Text(
                                    member.name.characters.firstOrNull ?? '?',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (member.role == '房主')
                                  Positioned(
                                    right: -3,
                                    top: -3,
                                    child: Icon(
                                      Icons.stars_rounded,
                                      size: 18,
                                      color: tokens.colors.warning,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            member.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: tokens.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 房间各功能区块的空状态占位：图标 + 说明文字 + 可选操作。
class RoomEmptyState extends StatelessWidget {
  /// 创建空状态，[icon]/[title] 为占位图标与文案，[action] 为可选操作按钮。
  const RoomEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.action,
  });

  /// 占位图标。
  final IconData icon;

  /// 说明文案。
  final String title;

  /// 可选的引导操作控件。
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: tokens.colors.textSecondary),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(fontSize: 13, color: tokens.colors.textSecondary),
          ),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

/// 房间聊天消息气泡：自己发的消息右对齐高亮，系统消息居中纯文本展示。
class RoomChatBubble extends StatelessWidget {
  /// 创建气泡，[message] 为要展示的房间聊天消息。
  const RoomChatBubble({super.key, required this.message});

  /// 要展示的消息。
  final RoomMessage message;
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    if (message.system) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message.text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: tokens.colors.textSecondary),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Align(
        alignment: message.fromMe
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: .85,
          child: Column(
            crossAxisAlignment: message.fromMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                message.author,
                style: TextStyle(
                  fontSize: 11,
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: message.fromMe
                      ? tokens.colors.accent
                      : tokens.colors.surfaceVariant,
                  borderRadius: tokens.shape.rMd,
                ),
                child: Text(
                  message.text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: message.fromMe
                        ? Colors.white
                        : tokens.colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
