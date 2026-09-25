import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';

/// 播放队列页面(深链入口),内容与播放器内的队列弹层一致。
class PlayerQueuePage extends StatelessWidget {
  const PlayerQueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ext.backgroundGradient,
          ),
        ),
        child: const SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 40),
            child: QueuePanel(),
          ),
        ),
      ),
    );
  }
}
