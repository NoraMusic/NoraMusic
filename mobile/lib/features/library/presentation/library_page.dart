import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/designsystem/nora_components.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/shared/presentation/page_state.dart';

class LibraryNotifier extends Notifier<PageState<void>> {
  @override
  PageState<void> build() => const PageContent(null);
}

final libraryProvider = NotifierProvider<LibraryNotifier, PageState<void>>(
  LibraryNotifier.new,
);

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryProvider);
    return Scaffold(
      key: const ValueKey('route-library'),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: NoraThemeExtension.of(context).backgroundGradient,
          ),
        ),
        child: SafeArea(
          child: switch (state) {
            PageLoading() => const Center(child: CircularProgressIndicator()),
            PageError(message: final message) => Center(child: Text(message)),
            _ => const _LibraryContent(),
          },
        ),
      ),
    );
  }
}

class _LibraryContent extends StatelessWidget {
  const _LibraryContent();

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 148),
      children: [
        PageHead(
          '音乐库',
          sub: '收藏、歌单与本地音乐',
          trailing: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: Icon(Icons.add, color: ext.textPrimary, size: 20),
          ),
        ),
        // 我的收藏
        _EntryRow(
          iconBg: const [Color(0xFFF43F5E), Color(0xFFEF4444)],
          icon: const Icon(Icons.favorite, size: 20, color: Colors.white),
          title: '我的收藏',
          sub: '16 首',
          onTap: () => context.push('/library/favorites'),
        ),
        const SizedBox(height: 8),
        // 3 tiles
        Row(
          children: [
            Expanded(
              child: _LibTile(
                iconBg: const [Color(0xFF34D399), Color(0xFF0EA5E9)],
                icon: const Icon(Icons.library_music, size: 19, color: Colors.white),
                label: '本地音乐',
                num: '6 首',
                onTap: () => context.push('/library/local'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _LibTile(
                iconBg: const [Color(0xFFFBBF24), Color(0xFFF97316)],
                icon: const Icon(Icons.history, size: 19, color: Colors.white),
                label: '最近播放',
                num: '86 首',
                onTap: () => context.push('/library/recent'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _LibTile(
                iconBg: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                icon: const Icon(Icons.download, size: 19, color: Colors.white),
                label: '下载管理',
                num: '4 个任务',
                onTap: () => context.push('/library/downloads'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _EntryRow(
          iconBg: const [Color(0xFF0EA5E9), Color(0xFF3B82F6)],
          icon: const Icon(Icons.upload, size: 19, color: Colors.white),
          title: '导入平台歌单',
          badge: const NoraBadge('开发中', kind: NoraBadgeKind.dev),
          sub: '粘贴链接,导入酷我 / 酷狗 / QQ / 网易 / 咪咕歌单',
          onTap: () => context.push('/library/playlists/import'),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '自建歌单',
          trailing: Text(
            '管理 ›',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: ext.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _UserPlaylistRow(name: '通勤路上', count: 16),
        _UserPlaylistRow(name: '睡前安静听', count: 6),
      ],
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.iconBg,
    required this.icon,
    required this.title,
    this.badge,
    this.sub,
    required this.onTap,
  });

  final List<Color> iconBg;
  final Widget icon;
  final String title;
  final Widget? badge;
  final String? sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.medium,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Row(
          children: [
            GradientIcon(colors: iconBg, size: 42, radius: 12, child: icon),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: ext.textPrimary,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 7),
                        badge!,
                      ],
                    ],
                  ),
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        sub!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: ext.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: ext.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _LibTile extends StatelessWidget {
  const _LibTile({
    required this.iconBg,
    required this.icon,
    required this.label,
    required this.num,
    required this.onTap,
  });

  final List<Color> iconBg;
  final Widget icon;
  final String label;
  final String num;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: NoraRadii.medium,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Column(
          children: [
            GradientIcon(colors: iconBg, size: 42, radius: 12, child: icon),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ext.textPrimary,
              ),
            ),
            Text(
              num,
              style: TextStyle(fontSize: 11, color: ext.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserPlaylistRow extends StatelessWidget {
  const _UserPlaylistRow({required this.name, required this.count});

  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return InkWell(
      onTap: () => context.push('/library/playlists'),
      borderRadius: NoraRadii.medium,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ext.surface,
          borderRadius: NoraRadii.medium,
          border: Border.all(color: ext.border),
          boxShadow: NoraColors.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [ext.accent, ext.accentSecondary],
                ),
                borderRadius: NoraRadii.medium,
              ),
              alignment: Alignment.center,
              child: Text(
                name.characters.first,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: ext.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$count 首',
                    style: TextStyle(
                      fontSize: 12,
                      color: ext.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: ext.textSecondary),
          ],
        ),
      ),
    );
  }
}
