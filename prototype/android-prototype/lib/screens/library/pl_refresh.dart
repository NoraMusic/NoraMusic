import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../state/app_state.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/dialog.dart';
import '../../widgets/toast.dart';

class PlRefreshScreen extends StatefulWidget {
  const PlRefreshScreen({super.key});

  @override
  State<PlRefreshScreen> createState() => _PlRefreshScreenState();
}

class _PlRefreshScreenState extends State<PlRefreshScreen> {
  static const _addIds = ['s04', 's08', 's14'];
  static const _delIds = ['s11'];

  List<Song> _resolve(List<String> ids) =>
      ids.map((id) => findSong(id)).whereType<Song>().toList();

  String get _plName {
    final id = router.arguments as String?;
    for (final p in appState.userPl) {
      if (p.id == id) return p.name;
    }
    return appState.userPl.isNotEmpty ? appState.userPl.first.name : '通勤路上';
  }

  Future<void> _apply(bool merge) async {
    final ok = await showAppDialog(
      context,
      title: merge ? '合并新增歌曲' : '替换为最新版本',
      message: merge
          ? '将把平台新增的 3 首歌曲追加到歌单末尾,已下架歌曲保留。'
          : '歌单将完全替换为平台最新版本(+3 / -1),本地独有改动会丢失。',
    );
    if (ok == true && mounted) {
      toast(merge ? '已合并 3 首新歌(演示)' : '歌单已更新为最新版本(演示)');
    }
  }

  @override
  Widget build(BuildContext context) {
    final add = _resolve(_addIds);
    final del = _resolve(_delIds);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop(
          '检查更新',
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: const [AppBadge('开发中', kind: 'dev')],
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Color(0x14FBBF24),
            borderRadius: BorderRadius.circular(kRadiusS),
            border: Border.all(color: Color(0x40FBBF24)),
          ),
          child: Row(
            children: [
              AppSvg(
                '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                size: 15,
                color: C.text2,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '正在对比「$_plName」与平台最新版本',
                  style: ts(12, color: C.text2),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(child: _stat('+3', '新增歌曲', C.ok)),
            const SizedBox(width: 10),
            Expanded(child: _stat('-1', '下架歌曲', C.danger)),
            const SizedBox(width: 10),
            Expanded(child: _stat('13', '保持不变', C.text)),
          ],
        ),
        const SizedBox(height: 6),
        const SizedBox(height: 12),
        SectionTitle('平台新增'),
        const SizedBox(height: 12),
        for (var i = 0; i < add.length; i++)
          RiseIn(
            index: i,
            child: _RefreshRow(song: add[i], added: true),
          ),
        const SizedBox(height: 12),
        SectionTitle('已下架'),
        const SizedBox(height: 12),
        for (var i = 0; i < del.length; i++)
          RiseIn(
            index: add.length + i,
            child: _RefreshRow(song: del[i], added: false),
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: AppButton(
                '合并新增',
                ghost: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onTap: () => _apply(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(
                '替换歌单',
                padding: const EdgeInsets.symmetric(vertical: 12),
                onTap: () => _apply(false),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _stat(String n, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(kRadiusM),
        border: Border.all(color: C.surfaceBorder),
      ),
      child: Column(
        children: [
          Text(
            n,
            style: numTs(20, w: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 3),
          Text(label, style: ts(11, color: C.text2)),
        ],
      ),
    );
  }
}

class _RefreshRow extends StatelessWidget {
  final Song song;
  final bool added;
  const _RefreshRow({required this.song, required this.added});

  @override
  Widget build(BuildContext context) {
    final body = Opacity(
      opacity: added ? 1 : 0.55,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          border: added
              ? Border(left: BorderSide(color: C.ok, width: 3))
              : null,
        ),
        child: Row(
          children: [
            CoverArt(song: song, size: 44, fontSize: 17),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15, w: FontWeight.w600, color: C.text).copyWith(
                      decoration: added
                          ? TextDecoration.none
                          : TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${song.artist} · ${song.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, color: C.text2),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppBadge(added ? '新增' : '已下架', kind: added ? 'ok' : 'blocked'),
          ],
        ),
      ),
    );
    if (!added) return body;
    return Pressable(onTap: () => appState.playSong(song), child: body);
  }
}
