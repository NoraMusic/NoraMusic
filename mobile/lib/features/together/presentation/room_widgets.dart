import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/together/application/room_hub.dart';

/// Local theme keeps room controls consistent with Nora's prototype tokens.
class RoomAppearance extends StatelessWidget {
  const RoomAppearance({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final theme = Theme.of(context);
    final surface = Color.alphaBlend(
      ext.surfaceVariant,
      ext.backgroundGradient.last,
    );
    return Theme(
      data: theme.copyWith(
        scaffoldBackgroundColor: ext.backgroundGradient.first,
        colorScheme: theme.colorScheme.copyWith(
          primary: ext.accent,
          onPrimary: Colors.white,
          surface: ext.backgroundGradient.first,
          onSurface: ext.textPrimary,
          onSurfaceVariant: ext.textSecondary,
          outline: ext.border,
        ),
        appBarTheme: theme.appBarTheme.copyWith(
          centerTitle: true,
          titleTextStyle: theme.textTheme.titleMedium?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: ext.textPrimary,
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
            borderRadius: NoraRadii.medium,
            borderSide: BorderSide(color: ext.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: NoraRadii.medium,
            borderSide: BorderSide(color: ext.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: NoraRadii.medium,
            borderSide: BorderSide(color: ext.accent),
          ),
        ),
        tabBarTheme: TabBarThemeData(
          labelColor: ext.accent,
          unselectedLabelColor: ext.textSecondary,
          labelStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: const TextStyle(fontSize: 13),
          indicatorColor: ext.accent,
          dividerColor: ext.border,
        ),
      ),
      child: child,
    );
  }
}

class RoomArtwork extends StatelessWidget {
  const RoomArtwork({super.key, this.url, this.size = 72});
  final String? url;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final fallback = ColoredBox(
      color: Color.alphaBlend(
        ext.accent.withValues(alpha: .12),
        ext.backgroundGradient.last,
      ),
      child: Center(
        child: Icon(Icons.album_outlined, size: size * .48, color: ext.accent),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: NoraRadii.medium,
        child: url == null
            ? fallback
            : Image.network(
                url!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class RoomTypeSelector extends StatelessWidget {
  const RoomTypeSelector({
    super.key,
    required this.duo,
    required this.onChanged,
  });
  final bool duo;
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

  Widget _type(
    BuildContext context,
    bool value,
    String title,
    String capacity,
    IconData icon,
  ) {
    final ext = NoraThemeExtension.of(context);
    final selected = duo == value;
    final colors = value
        ? const [Color(0xFFDB2777), Color(0xFFE34860)]
        : ext.sourceActionGradient;
    return Semantics(
      label: '$title，$capacity',
      checked: selected,
      inMutuallyExclusiveGroup: true,
      enabled: onChanged != null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey(value ? 'room-type-duo' : 'room-type-multi'),
          borderRadius: NoraRadii.medium,
          onTap: onChanged == null ? null : () => onChanged!(value),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected ? ext.accent.withValues(alpha: .08) : ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(
                color: selected ? ext.accent : ext.border,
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
                      color: selected ? ext.accent : ext.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: ext.textPrimary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  capacity,
                  style: TextStyle(fontSize: 12, color: ext.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RoomFieldHeading extends StatelessWidget {
  const RoomFieldHeading(this.title, {super.key, this.trailing});
  final String title;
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

class RoomNowPlaying extends StatelessWidget {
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

  String _time(int ms) {
    final seconds = ms ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      key: const ValueKey('room-now-playing'),
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color.alphaBlend(ext.surface, ext.backgroundGradient.last),
        border: Border.all(color: ext.border),
        borderRadius: NoraRadii.large,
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
                        color: ext.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: ext.textSecondary),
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
                    color: isFavorite ? NoraColors.favPink : ext.textSecondary,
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
                style: TextStyle(fontSize: 11, color: ext.textSecondary),
              ),
              Text(
                _time(durationMs),
                style: TextStyle(fontSize: 11, color: ext.textSecondary),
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

class RoomMemberStrip extends StatelessWidget {
  const RoomMemberStrip({super.key, required this.members});
  final List<RoomMemberView> members;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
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
                style: TextStyle(fontSize: 12, color: ext.textSecondary),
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
                                      color: ext.warning,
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
                              color: ext.textSecondary,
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

class RoomEmptyState extends StatelessWidget {
  const RoomEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.action,
  });
  final IconData icon;
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: ext.textSecondary),
          const SizedBox(height: 12),
          Text(title, style: TextStyle(fontSize: 13, color: ext.textSecondary)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

class RoomChatBubble extends StatelessWidget {
  const RoomChatBubble({super.key, required this.message});
  final RoomMessage message;
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    if (message.system) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message.text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: ext.textSecondary),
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
                style: TextStyle(fontSize: 11, color: ext.textSecondary),
              ),
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: message.fromMe
                      ? ext.sourceActionGradient.first
                      : ext.surfaceVariant,
                  borderRadius: NoraRadii.medium,
                ),
                child: Text(
                  message.text,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: message.fromMe ? Colors.white : ext.textPrimary,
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
