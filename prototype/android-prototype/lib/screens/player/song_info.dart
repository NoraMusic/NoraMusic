import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';

const _infoQual = {
  'local': ['FLAC', '无损 FLAC · 24bit/96kHz', 2304],
  'wy': ['FLAC', '无损 · FLAC', 998],
  'tx': ['FLAC', '无损 · FLAC', 998],
  'kw': ['MP3', '高品质 · 320kbps', 320],
  'kg': ['MP3', '高品质 · 320kbps', 320],
  'mg': ['MP3', '标准 · 192kbps', 192],
};

class SongInfoScreen extends StatefulWidget {
  const SongInfoScreen({super.key});

  @override
  State<SongInfoScreen> createState() => _SongInfoScreenState();
}

class _SongInfoScreenState extends State<SongInfoScreen> {
  @override
  void initState() {
    super.initState();
    appState.addListener(_onState);
  }

  void _onState() {
    if (!mounted) return;
    setState(() {});
  }

  @override
  void dispose() {
    appState.removeListener(_onState);
    super.dispose();
  }

  List<(String, String, bool)> _rows(Song s) {
    final q = _infoQual[s.source] ?? _infoQual['wy']!;
    final kbps = q[2] as int;
    return [
      ('歌曲名', s.title, false),
      ('艺术家', s.artist, false),
      ('专辑', s.album, false),
      ('时长', s.durationText, true),
      ('来源', SRC_NAMES[s.source] ?? s.source, false),
      ('音质', q[1] as String, false),
      ('格式', q[0] as String, false),
      ('码率', '$kbps kbps', true),
      ('估算大小', '${(s.duration * kbps / 8 / 1024).toStringAsFixed(1)}MB', true),
      ('歌曲 ID', s.id, true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = appState.currentSong ?? SONGS.first;
    final rows = _rows(s);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        SubPageTop('歌曲信息'),
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 4, 2, 14),
          child: Row(
            children: [
              CoverArt(song: s, size: 56, radius: 14, fontSize: 20),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(16, w: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${s.artist} · ${SRC_NAMES[s.source] ?? s.source}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(12, color: C.text2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    border: i == rows.length - 1
                        ? null
                        : Border(bottom: BorderSide(color: C.surfaceBorder)),
                  ),
                  child: Row(
                    children: [
                      Text(rows[i].$1, style: ts(12, color: C.text2)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          rows[i].$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: rows[i].$3
                              ? numTs(12.5, w: FontWeight.w600)
                              : ts(12.5, w: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            '以上为原型演示元数据,正式客户端将读取音源或本地文件标签。',
            textAlign: TextAlign.center,
            style: ts(11.5, color: C.text2, height: 1.6),
          ),
        ),
      ],
    );
  }
}
