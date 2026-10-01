import 'package:flutter/material.dart';
import 'package:noramusic/theme/app_theme.dart';
import 'package:noramusic/theme/builtin/nora_light_theme.dart';
import 'package:noramusic/designsystem/playlist_card.dart';
import 'package:noramusic/designsystem/setting_row.dart';
import 'package:noramusic/designsystem/track_row.dart';
import 'package:noramusic/designsystem/view_states.dart';

void main() => runApp(const _Preview());

final _space = noraLightTokens.space;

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
    theme: buildThemeData(noraLightTokens),
    home: Scaffold(
      appBar: AppBar(title: const Text('设计系统预览')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.all(_space.lg),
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
            SizedBox(height: _space.lg),
            const PlaylistCard(
              title: '这个周末适合反复播放的歌单',
              playCount: '12 首',
              gradient: [Color(0xFF3B82F6), Color(0xFF22D3EE)],
              source: '平台',
            ),
            SizedBox(height: _space.lg),
            const SettingRow(
              title: '云同步',
              description: '同步收藏与个人歌单',
              unavailableReason: '尚未配置云服务',
            ),
            SizedBox(height: _space.sm),
            Text('播放 $_plays · 更多 $_more'),
            SizedBox(height: _space.lg),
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
