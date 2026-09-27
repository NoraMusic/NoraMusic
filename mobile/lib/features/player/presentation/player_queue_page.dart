import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_backdrop.dart';
import 'package:noramusic/features/player/presentation/player_sheets.dart';

/// 播放队列页面(深链入口),内容与播放器内的队列弹层一致。
class PlayerQueuePage extends StatelessWidget {
  const PlayerQueuePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: NoraPageBackdrop(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: QueuePanel(),
          ),
        ),
      ),
    );
  }
}
