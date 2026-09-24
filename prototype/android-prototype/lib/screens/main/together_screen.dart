import 'package:flutter/material.dart';

import '../../core/router.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_svg.dart';
import '../../widgets/common.dart';
import '../../widgets/cover.dart';
import '../main/library_screen.dart';

class TogetherScreen extends StatelessWidget {
  const TogetherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 190),
      children: [
        PageHead('一起听', sub: '和朋友实时同步听歌', trailing: const AppBadge('Beta')),
        // Hero
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0891B2)],
              stops: [0, 0.45, 1],
            ),
            borderRadius: BorderRadius.circular(kRadiusL),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.35),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '音乐,一起听更有感觉',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '创建房间邀请好友,播放进度实时同步,\n共享队列、边听边聊。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.85),
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      AppButton('创建房间', onTap: () => go('lt-create')),
                      const SizedBox(width: 10),
                      AppButton(
                        '加入房间',
                        ghost: true,
                        onTap: () => go('lt-join'),
                      ),
                    ],
                  ),
                ],
              ),
              Positioned(
                right: 0,
                top: 0,
                child: SpectrumBars(
                  playing: true,
                  color: Colors.white.withValues(alpha: 0.85),
                  height: 22,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionTitle(
          '最近房间',
          trailing: GestureDetector(
            onTap: () => go('lt-recent'),
            child: Text(
              '历史 ›',
              style: ts(12, w: FontWeight.w500, color: C.text2),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < appState.recentRooms.length; i++)
          RiseIn(index: i, child: _RoomRow(appState.recentRooms[i])),
        if (appState.recentRooms.isEmpty)
          Text('暂无最近房间', style: ts(13, color: C.text2)),
        const SizedBox(height: 24),
        const SectionTitle('功能说明'),
        const SizedBox(height: 12),
        CardBox(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              RiseIn(
                index: 0,
                child: _featItem(
                  colors: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
                  icon: '<path d="M4 12a8 8 0 0 1 16 0M4 12v5a2 2 0 0 0 2 2h1v-7H6a2 2 0 0 0-2 0zM20 12v5a2 2 0 0 1-2 2h-1v-7h1a2 2 0 0 1 2 0z"/>',
                  title: '同步播放',
                  desc: '房主操作播放 / 暂停 / 切歌,全员进度毫秒级对齐。',
                ),
              ),
              RiseIn(
                index: 1,
                child: _featItem(
                  colors: const [Color(0xFF0EA5E9), Color(0xFF34D399)],
                  icon: '<path d="M4 6h16M4 12h16M4 18h10"/>',
                  title: '共享队列',
                  desc: '房间成员都可以点歌,按顺序进入公共播放队列。',
                ),
              ),
              RiseIn(
                index: 2,
                child: _featItem(
                  colors: const [Color(0xFFF59E0B), Color(0xFFF97316)],
                  icon: '<path d="M21 12a8 8 0 1 1-3.1-6.3L21 4l-1 3.6A7.9 7.9 0 0 1 21 12z"/><path d="M8 12h.01M12 12h.01M16 12h.01"/>',
                  title: '房间聊天',
                  desc: '文字与表情实时互动,不错过任何一句吐槽。',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _featItem({
    required List<Color> colors,
    required String icon,
    required String title,
    required String desc,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EntryIcon(
            colors: colors,
            size: 34,
            radius: 10,
            child: AppSvg(icon, size: 17, color: Colors.white),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title, style: ts(14, w: FontWeight.w600)),
                    const SizedBox(width: 7),
                    const AppBadge('即将支持'),
                  ],
                ),
                const SizedBox(height: 3),
                Text(desc, style: ts(12, color: C.text2, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomRow extends StatelessWidget {
  final RoomSession room;
  const _RoomRow(this.room);

  @override
  Widget build(BuildContext context) {
    return EntryRow(
      iconBg: const [Color(0xFF3B82F6), Color(0xFF22D3EE)],
      icon: const AppSvg(
        '<path d="M17 21v-2a4 4 0 0 0-4-4H7a4 4 0 0 0-4 4v2"/><circle cx="10" cy="7" r="4"/><path d="M21 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
        size: 19,
        color: Colors.white,
      ),
      title: Text(room.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      sub: '${room.members} 人在线 · 口令 ${room.code}',
      onTap: () {
        appState.enterRoom(room);
        go('lt-room');
      },
    );
  }
}
