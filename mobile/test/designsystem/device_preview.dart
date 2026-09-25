import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/playlist_card.dart';
import 'package:noramusic/designsystem/setting_row.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';

void main() => runApp(const _Preview());

class _Preview extends StatefulWidget {
  const _Preview();

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  int _plays = 0;
  int _more = 0;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: NoraTheme.light,
    darkTheme: NoraTheme.dark,
    themeMode: ThemeMode.system,
    home: Scaffold(
      appBar: AppBar(title: const Text('设计系统预览')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(NoraSpacing.s16),
          children: [
            TrackRow(
              title: '沿着海岸线一直走到日落',
              artist: '一位名字很长的创作者',
              album: '傍晚电台',
              source: '本地',
              isPlaying: _plays > 0,
              onTap: () => setState(() => _plays++),
              onMore: () => setState(() => _more++),
            ),
            const SizedBox(height: NoraSpacing.s16),
            const PlaylistCard(
              title: '这个周末适合反复播放的歌单',
              playCount: '12 首',
              gradient: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              source: '平台',
            ),
            const SizedBox(height: NoraSpacing.s16),
            const SettingRow(
              title: '云同步',
              description: '同步收藏与个人歌单',
              unavailableReason: '尚未配置云服务',
            ),
            const SizedBox(height: NoraSpacing.s8),
            Text('播放 $_plays · 更多 $_more'),
            const SizedBox(height: NoraSpacing.s16),
            const SizedBox(
              height: 210,
              child: EmptyState(
                title: '还没有收藏',
                description: '遇到喜欢的歌曲时，可以将它加入音乐库。',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
