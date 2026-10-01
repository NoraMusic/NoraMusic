import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/together/presentation/enhanced_chat_tab.dart';
import 'package:noramusic/features/together/presentation/room_ui_components.dart';
import 'package:noramusic/features/together/presentation/room_entry_components.dart';
import 'package:noramusic/features/together/application/room_hub.dart';

/// 增强版房间页面示例
///
/// 这个文件展示如何集成新的UI组件
/// 可以逐步将这些改进应用到现有的 RoomPage 中
class EnhancedRoomPageExample extends ConsumerStatefulWidget {
  const EnhancedRoomPageExample({
    super.key,
    required this.roomId,
  });

  final String roomId;

  @override
  ConsumerState<EnhancedRoomPageExample> createState() =>
      _EnhancedRoomPageExampleState();
}

class _EnhancedRoomPageExampleState
    extends ConsumerState<EnhancedRoomPageExample> {
  bool _expandedPlayer = true;

  // 模拟数据
  final _mockMembers = const [
    RoomMember(name: '房主', isOwner: true),
    RoomMember(name: '用户A'),
    RoomMember(name: '用户B'),
    RoomMember(name: '用户C'),
  ];

  final _mockQueue = const [
    QueueTrack(
      title: '夜曲',
      artist: '周杰伦',
      requestedBy: '房主',
      coverUrl: null,
    ),
    QueueTrack(
      title: '晴天',
      artist: '周杰伦',
      requestedBy: '用户A',
      coverUrl: null,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(
            children: [
              Text('我的房间', maxLines: 1, overflow: TextOverflow.ellipsis),
              SizedBox(height: 3),
              Text(
                '多人房',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '邀请好友',
              icon: const Icon(Icons.share_outlined),
              onPressed: () {
                // 显示邀请弹窗
                _showInviteSheet(context);
              },
            ),
            IconButton(
              tooltip: '房间设置',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () {
                // 跳转到设置页面
              },
            ),
          ],
        ),
        body: Padding(
          padding: const EdgeInsets.only(bottom: 156),
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    // 播放区域（可折叠）
                    if (_expandedPlayer)
                      EnhancedRoomNowPlaying(
                        title: '夜曲',
                        artist: '周杰伦',
                        coverUrl: null,
                        playing: true,
                        positionMs: 45000,
                        durationMs: 240000,
                        status: RoomSyncStatus(
                          statusText: '本机正在跟随',
                          hasError: false,
                        ),
                        onPlay: () {
                          // 播放/暂停逻辑
                        },
                        onPrevious: () {
                          // 上一首逻辑
                        },
                        onNext: () {
                          // 下一首逻辑
                        },
                        onSeek: (value) {
                          // 拖动进度条逻辑
                        },
                      ),

                    // 成员条
                    RoomMemberStrip(members: _mockMembers),

                    // 操作栏
                    RoomActionBar(
                      expanded: _expandedPlayer,
                      onToggleExpand: () {
                        setState(() => _expandedPlayer = !_expandedPlayer);
                      },
                      onAddSong: () {
                        // 显示点歌弹窗
                      },
                      enabled: true,
                    ),
                  ],
                ),
              ),
            ],
            body: Column(
              children: [
                // TabBar
                TabBar(
                  tabs: const [
                    Tab(text: '队列 (2)'),
                    Tab(text: '审批 (0)'),
                    Tab(text: '聊天'),
                  ],
                ),

                // TabBarView
                Expanded(
                  child: TabBarView(
                    children: [
                      // 队列标签页
                      _buildQueueTab(),

                      // 审批标签页
                      _buildApprovalTab(),

                      // 聊天标签页（使用新的增强组件）
                      EnhancedChatTab(
                        roomId: widget.roomId,
                        enabled: true,
                        onSendMessage: (type, payload) async {
                          // 发送消息到服务器
                          print('发送消息: $type, $payload');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQueueTab() {
    return ListView(
      children: [
        if (_mockQueue.isEmpty)
          const RoomEmptyState(
            icon: Icons.queue_music,
            title: '暂无歌曲',
            description: '点击右上角「点歌」按钮添加歌曲',
          )
        else
          for (var i = 0; i < _mockQueue.length; i++)
            QueueTrackCard(
              track: _mockQueue[i],
              isPlaying: i == 0,
              canOperate: true,
              onTap: () {
                // 播放这首歌
              },
              onMenu: () {
                // 显示菜单
                _showTrackMenu(_mockQueue[i]);
              },
            ),
      ],
    );
  }

  Widget _buildApprovalTab() {
    return ListView(
      children: const [
        RoomEmptyState(
          icon: Icons.playlist_add_check,
          title: '暂无待审批的点歌申请',
        ),
      ],
    );
  }

  void _showTrackMenu(QueueTrack track) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.arrow_upward, color: tokens.colors.textPrimary),
              title: const Text('上移'),
              onTap: () {
                Navigator.pop(context);
                // 上移逻辑
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: tokens.colors.danger),
              title: Text('移除歌曲', style: TextStyle(color: tokens.colors.danger)),
              onTap: () {
                Navigator.pop(context);
                // 移除逻辑
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showInviteSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text(
                    '邀请好友',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              InvitationCodeCard(
                code: 'ABCD-1234',
                expiry: DateTime.now().add(const Duration(days: 1)),
              ),
              const SizedBox(height: 16),
              // 这里可以添加复制链接和分享按钮
            ],
          ),
        ),
      ),
    );
  }
}
