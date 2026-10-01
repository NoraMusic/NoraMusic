import 'package:flutter/material.dart';

import '../../data/mock_data.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../../widgets/toast.dart';

const _rcRecent = [
  ('s03', '12 分钟前'),
  ('s01', '2 小时前'),
  ('s09', '3 小时前'),
  ('s16', '昨天 22:14'),
  ('s07', '昨天 18:02'),
  ('s13', '3 天前'),
  ('s05', '上周'),
];

const _rcMost = [
  ('s01', 32),
  ('s03', 27),
  ('s08', 19),
  ('s09', 15),
  ('s06', 12),
  ('s16', 9),
  ('s04', 7),
];

const _rcBars = [
  ('一', 0.34, 32, '周一'),
  ('二', 0.57, 54, '周二'),
  ('三', 0.43, 41, '周三'),
  ('四', 0.72, 68, '周四'),
  ('五', 0.58, 55, '周五'),
  ('六', 1.0, 95, '周六'),
  ('日', 0.49, 47, '今天'),
];

class RecentScreen extends StatefulWidget {
  const RecentScreen({super.key});

  @override
  State<RecentScreen> createState() => _RecentScreenState();
}

class _RecentScreenState extends State<RecentScreen> {
  int _tab = 0; // 0 最近播放 / 1 最常播放

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      children: [
        const SubPageTop('最近播放'),
        Row(
          children: [
            _stat(richValue: _richNum('47', ' 分钟'), label: '今日听歌'),
            const SizedBox(width: 10),
            _stat(richValue: _richNum('5.2', ' 小时'), label: '本周听歌'),
            const SizedBox(width: 10),
            _stat(
              richValue: Text(
                '周杰伦',
                style: ts(15, w: FontWeight.w800),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              label: '最常听歌手',
            ),
          ],
        ),
        CardBox(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
          child: SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < _rcBars.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _bar(i)),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        SegControl(
          items: const ['最近播放', '最常播放'],
          index: _tab,
          onChanged: (i) => setState(() => _tab = i),
        ),
        const SizedBox(height: 8),
        if (_tab == 0)
          for (var i = 0; i < _rcRecent.length; i++)
            RiseIn(
              index: i,
              child: Builder(
                builder: (context) {
                  final s = findSong(_rcRecent[i].$1)!;
                  return SongRow(
                    song: s,
                    rank: i + 1,
                    sub: '${s.artist} · ${_rcRecent[i].$2}',
                    showTag: false,
                    onTap: () {
                      appState.playSong(s);
                      toast('正在播放:${s.title}');
                    },
                  );
                },
              ),
            )
        else
          for (var i = 0; i < _rcMost.length; i++)
            RiseIn(
              index: i,
              child: Builder(
                builder: (context) {
                  final s = findSong(_rcMost[i].$1)!;
                  return SongRow(
                    song: s,
                    rank: i + 1,
                    tagText: '${_rcMost[i].$2} 次',
                    onTap: () {
                      appState.playSong(s);
                      toast('正在播放:${s.title}');
                    },
                  );
                },
              ),
            ),
      ],
    );
  }

  Widget _richNum(String n, String unit) {
    return RichText(
      maxLines: 1,
      text: TextSpan(
        children: [
          TextSpan(
            text: n,
            style: numTs(17, w: FontWeight.w800, color: C.text),
          ),
          TextSpan(
            text: unit,
            style: ts(11, w: FontWeight.w600, color: C.text),
          ),
        ],
      ),
    );
  }

  Widget _stat({required Widget richValue, required String label}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(kRadiusM),
          border: Border.all(color: C.surfaceBorder),
        ),
        child: Column(
          children: [
            richValue,
            const SizedBox(height: 4),
            Text(label, style: ts(10.5, color: C.text2)),
          ],
        ),
      ),
    );
  }

  Widget _bar(int i) {
    final b = _rcBars[i];
    final today = i == _rcBars.length - 1;
    return Pressable(
      onTap: () => toast('${b.$4}:听歌 ${b.$3} 分钟'),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: b.$2,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 26),
                  decoration: BoxDecoration(
                    gradient: today ? C.accentGrad : null,
                    color: today ? null : C.surface2,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
                      bottom: Radius.circular(3),
                    ),
                    boxShadow: today
                        ? [
                            BoxShadow(
                              color: C.accent.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ]
                        : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            b.$1,
            style: ts(
              10,
              color: today ? C.accent : C.text2,
              w: today ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}
