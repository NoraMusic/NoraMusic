import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/icons.dart';
import '../../widgets/toast.dart';
import '../discover/discover_sheets.dart';
import '../sheets/sheet_registry.dart';

class LocalMusicScreen extends StatefulWidget {
  const LocalMusicScreen({super.key});

  @override
  State<LocalMusicScreen> createState() => _LocalMusicScreenState();
}

class _LocalMusicScreenState extends State<LocalMusicScreen>
    with SingleTickerProviderStateMixin {
  String _query = '';
  bool _scanning = false;
  late final AnimationController _scanCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );
  final List<Song> _local = List.of(LOCAL_SONGS);

  @override
  void dispose() {
    _scanCtrl.dispose();
    super.dispose();
  }

  Future<void> _rescan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    _scanCtrl.forward(from: 0);
    await Future.delayed(const Duration(milliseconds: 1700));
    if (!mounted) return;
    setState(() => _scanning = false);
    toast('扫描完成:共 ${_local.length} 首,无新增');
  }

  @override
  Widget build(BuildContext context) {
    final list = _query.isEmpty
        ? _local
        : _local
              .where(
                (s) => s.title.contains(_query) || s.artist.contains(_query),
              )
              .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      children: [
        const SubPageTop('本地音乐'),
        CardBox(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('扫描目录', style: ts(14, w: FontWeight.w700)),
                  AppBadge('已扫描 ${_local.length} 首', kind: 'ok'),
                ],
              ),
              const SizedBox(height: 6),
              _dir('/storage/emulated/0/Music', '4 首'),
              _dir('/storage/emulated/0/Download', '2 首'),
              if (_scanning)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: 4,
                      child: AnimatedBuilder(
                        animation: _scanCtrl,
                        builder: (context, _) => Stack(
                          children: [
                            Container(color: C.surface2),
                            FractionallySizedBox(
                              widthFactor: Curves.easeOut.transform(
                                _scanCtrl.value,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  gradient: C.accentGrad,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AppButton(
                  _scanning ? '扫描中…' : '重新扫描',
                  ghost: true,
                  onTap: _scanning ? null : _rescan,
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: C.ok.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(kRadiusS),
            border: Border.all(color: C.ok.withValues(alpha: 0.25)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: AppSvg(
                  '<circle cx="12" cy="12" r="9"/><path d="M12 8v5M12 16.5h.01"/>',
                  size: 15,
                  color: C.ok,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '已通过 SAF 授权访问以上目录;移除授权后本地歌曲将不可播放。',
                  style: ts(12, color: C.text2, height: 1.55),
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: C.surfaceBorder),
          ),
          child: Row(
            children: [
              AppSvg(AppIconPaths.search, size: 14, color: C.text2),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: ts(13),
                  cursorColor: C.accent,
                  decoration: InputDecoration(
                    hintText: '搜索本地歌曲',
                    hintStyle: ts(13, color: C.text2),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(
              child: Text('未找到匹配的本地歌曲', style: ts(13, color: C.text2)),
            ),
          )
        else
          for (var i = 0; i < list.length; i++)
            RiseIn(
              index: i,
              child: _LocalRow(
                song: list[i],
                rank: i + 1,
                onMore: () {
                  localSheetSong = list[i];
                  openSheet(context, 'local-song-actions');
                },
              ),
            ),
      ],
    );
  }

  Widget _dir(String path, String count) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          AppSvg(
            '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z"/>',
            size: 16,
            color: C.text2,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              path,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(12, color: C.text2),
            ),
          ),
          Text(count, style: numTs(12, color: C.text2)),
        ],
      ),
    );
  }
}

class _LocalRow extends StatelessWidget {
  final Song song;
  final int rank;
  final VoidCallback onMore;
  const _LocalRow({
    required this.song,
    required this.rank,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () {
        appState.playSong(song);
        toast('正在播放:${song.title}');
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        child: Row(
          children: [
            SongRank(rank: rank),
            const SizedBox(width: 6),
            CoverArt(song: song, size: 44, fontSize: 17),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, w: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: C.surface2,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text('本地', style: ts(10, color: C.text2)),
                      ),
                    ],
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
            const DownloadedMark(),
            Pressable(
              onTap: onMore,
              child: SizedBox(
                width: 32,
                height: 32,
                child: Center(
                  child: AppSvg(
                    '<circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/>',
                    size: 17,
                    color: C.text2,
                    filled: true,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
