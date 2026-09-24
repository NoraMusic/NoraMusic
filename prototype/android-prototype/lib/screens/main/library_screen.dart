import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../sheets/sheet_registry.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() => setState(() {});

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        PageHead(
          '音乐库',
          sub: '收藏、歌单与本地音乐',
          trailing: IconBtn(
            icon: AppSvg(
              '<path d="M12 5v14M5 12h14"/>',
              size: 18,
              color: C.text,
            ),
            onTap: () => openSheet(context, 'pl-create'),
          ),
        ),
        // 我的收藏
        EntryRow(
          iconBg: const [AppColors.favPink, Color(0xFFEF4444)],
          icon: const AppSvg(
            '<path d="M12 21.35l-1.45-1.32C5.4 15.36 2 12.28 2 8.5 2 5.42 4.42 3 7.5 3c1.74 0 3.41.81 4.5 2.09C13.09 3.81 14.76 3 16.5 3 19.58 3 22 5.42 22 8.5c0 3.78-3.4 6.86-8.55 11.54L12 21.35z"/>',
            size: 20,
            color: Colors.white,
            filled: true,
          ),
          title: const Text('我的收藏'),
          sub: '${appState.favorites.length} 首',
          onTap: () => go('favorites'),
        ),
        const SizedBox(height: 8),
        // 3 tiles
        Row(
          children: [
            Expanded(
              child: RiseIn(
                index: 0,
                child: _LibTile(
                  iconBg: const [Color(0xFF34D399), Color(0xFF0EA5E9)],
                  icon: const AppSvg(
                    '<path d="M9 18V6l12-3v12"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="15" r="3"/>',
                    size: 19,
                    color: Colors.white,
                  ),
                  label: '本地音乐',
                  num: '${LOCAL_SONGS.length} 首',
                  onTap: () => go('local-music'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: RiseIn(
                index: 1,
                child: _LibTile(
                  iconBg: const [Color(0xFFFBBF24), Color(0xFFF97316)],
                  icon: const AppSvg(
                    '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 3"/>',
                    size: 19,
                    color: Colors.white,
                  ),
                  label: '最近播放',
                  num: '86 首',
                  onTap: () => go('recent'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: RiseIn(
                index: 2,
                child: _LibTile(
                  iconBg: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  icon: const AppSvg(
                    '<path d="M12 3v12M6 11l6 6 6-6M4 21h16"/>',
                    size: 19,
                    color: Colors.white,
                  ),
                  label: '下载管理',
                  num: '${appState.dlTasks.length} 个任务',
                  onTap: () => go('downloads'),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        EntryRow(
          iconBg: const [Color(0xFF0EA5E9), Color(0xFF3B82F6)],
          icon: const AppSvg(
            '<path d="M12 3v12M6 9l6-6 6 6M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-2"/>',
            size: 19,
            color: Colors.white,
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('导入平台歌单', style: ts(15, w: FontWeight.w600)),
              const SizedBox(width: 7),
              const AppBadge('开发中', kind: 'dev'),
            ],
          ),
          sub: '粘贴链接,导入酷我 / 酷狗 / QQ / 网易 / 咪咕歌单',
          onTap: () => go('pl-import'),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '自建歌单',
          trailing: Text(
            '管理 ›',
            style: ts(12, w: FontWeight.w500, color: C.text2),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < appState.userPl.length; i++)
          RiseIn(index: i, child: _UserPlRow(appState.userPl[i])),
        if (appState.savedCollections.isNotEmpty) ...[
          const SizedBox(height: 24),
          const SectionTitle('收藏的歌单与专辑'),
          const SizedBox(height: 12),
          for (final collection in appState.savedCollections.values)
            _UserPlRow(collection, saved: true),
        ],
      ],
    );
  }
}

class _UserPlRow extends StatelessWidget {
  final Playlist pl;
  final bool saved;
  const _UserPlRow(this.pl, {this.saved = false});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        if (saved) {
          go('pl-detail', arguments: PlaylistTarget(pl.id, snapshot: pl));
        } else {
          go('pl-user', arguments: pl.id);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            CoverArt(
              colors: pl.cover,
              title: pl.name,
              asset: pl.coverAsset,
              size: 56,
              radius: 14,
              fontSize: 21,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          pl.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, w: FontWeight.w600),
                        ),
                      ),
                      if (pl.src.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: C.surface2,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            SRC_NAMES[pl.src] ?? pl.src,
                            style: ts(10, color: C.text2),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('${pl.count} 首', style: numTs(12, color: C.text2)),
                ],
              ),
            ),
            AppSvg('<path d="M9 6l6 6-6 6"/>', size: 18, color: C.text2),
          ],
        ),
      ),
    );
  }
}

class _LibTile extends StatelessWidget {
  final List<Color> iconBg;
  final Widget icon;
  final String label;
  final String num;
  final VoidCallback onTap;
  const _LibTile({
    required this.iconBg,
    required this.icon,
    required this.label,
    required this.num,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Column(
          children: [
            EntryIcon(colors: iconBg, size: 42, radius: 12, child: icon),
            const SizedBox(height: 8),
            Text(label, style: ts(12, w: FontWeight.w600)),
            Text(num, style: numTs(11, color: C.text2)),
          ],
        ),
      ),
    );
  }
}

// 通用入口行(entry-row)
class EntryRow extends StatelessWidget {
  final List<Color> iconBg;
  final Widget icon;
  final Widget title;
  final String? sub;
  final VoidCallback? onTap;
  final Widget? trailing;
  const EntryRow({
    super.key,
    required this.iconBg,
    required this.icon,
    required this.title,
    this.sub,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap ?? () {},
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Row(
          children: [
            EntryIcon(colors: iconBg, child: icon),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle(
                    style: ts(15, w: FontWeight.w600),
                    child: title,
                  ),
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        sub!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(12, color: C.text2),
                      ),
                    ),
                ],
              ),
            ),
            trailing ??
                AppSvg('<path d="M9 6l6 6-6 6"/>', size: 18, color: C.text2),
          ],
        ),
      ),
    );
  }
}
