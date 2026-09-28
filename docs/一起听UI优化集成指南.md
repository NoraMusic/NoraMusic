# 一起听页面UI优化 - 集成指南

## 概述

本指南说明如何将新开发的UI组件集成到现有的一起听功能中。

## 已完成的组件

### 1. 核心组件文件

```
mobile/lib/features/together/
├── application/
│   ├── audio_service.dart          # 音频录制和播放服务
│   └── chat_state.dart             # 聊天状态管理
└── presentation/
    ├── chat_components.dart        # 聊天消息气泡组件
    ├── chat_input.dart             # 增强的输入栏组件
    ├── enhanced_chat_tab.dart      # 集成版聊天标签页
    ├── room_ui_components.dart     # 播放区域和房间组件
    ├── room_entry_components.dart  # 入口页和设置页组件
    └── enhanced_room_page_example.dart  # 完整示例页面
```

### 2. 功能清单

- ✅ 文字消息气泡（左右对齐）
- ✅ 语音消息气泡（带播放动画）
- ✅ 表情包消息气泡
- ✅ 语音录制（长按录音）
- ✅ 表情包选择器（Emoji/表情包/收藏）
- ✅ 增强的播放区域（大封面+圆形按钮）
- ✅ 成员头像条
- ✅ 队列歌曲卡片
- ✅ 审批请求卡片
- ✅ 状态管理（Riverpod）

## 集成步骤

### 步骤 1: 添加依赖

在 `pubspec.yaml` 中添加必要的依赖：

```yaml
dependencies:
  # 已有依赖...
  flutter_riverpod: ^2.4.0
  path_provider: ^2.1.0
  
  # 音频功能（可选，当前为模拟实现）
  # record: ^5.0.0            # 录音
  # just_audio: ^0.9.36       # 播放
  # permission_handler: ^11.0.1  # 权限管理
```

### 步骤 2: 替换聊天标签页

在 `room_pages.dart` 的 `RoomPage` 中，将现有的聊天标签页替换为增强版：

```dart
// 找到现有的聊天标签页代码（约 779-837 行）
Column(
  children: [
    Expanded(
      child: ListView(
        children: [
          if (room.messages.isEmpty)
            const RoomEmptyState(
              icon: Icons.chat_bubble_outline,
              title: '暂无消息',
            ),
          for (final message in room.messages)
            RoomChatBubble(message: message),
        ],
      ),
    ),
    // ... 旧的输入栏
  ],
)

// 替换为：
EnhancedChatTab(
  roomId: widget.roomId,
  enabled: enabled,
  onSendMessage: (type, payload) => command(type, payload),
)
```

### 步骤 3: 添加导入

在 `room_pages.dart` 顶部添加导入：

```dart
import 'package:noramusic/features/together/presentation/enhanced_chat_tab.dart';
import 'package:noramusic/features/together/presentation/room_ui_components.dart';
import 'package:noramusic/features/together/presentation/room_entry_components.dart';
import 'package:noramusic/features/together/application/chat_state.dart';
```

### 步骤 4: 优化播放区域（可选）

将现有的 `RoomNowPlaying` 替换为 `EnhancedRoomNowPlaying`：

```dart
// 找到现有的播放区域（约 510-600 行）
RoomNowPlaying(
  title: current?.track.title ?? '共享队列暂无播放',
  artist: current?.track.artistNames.join(' / ') ?? '等待第一首歌',
  // ...
)

// 替换为：
EnhancedRoomNowPlaying(
  title: current?.track.title ?? '共享队列暂无播放',
  artist: current?.track.artistNames.join(' / ') ?? '等待第一首歌',
  coverUrl: current?.track.coverUrl,
  playing: room.playing,
  positionMs: position,
  durationMs: duration,
  status: follower == null
      ? RoomSyncStatus(
          statusText: room.canControlPlayback ? '房主控制播放' : '跟随房间播放',
        )
      : ListenableBuilder(
          listenable: follower,
          builder: (context, _) => RoomSyncStatus(
            statusText: follower.error ?? _getStatusText(follower.status),
            hasError: follower.error != null,
            onRetry: follower.error != null ? follower.retry : null,
          ),
        ),
  onPrevious: control && room.queue.isNotEmpty
      ? () => _skip(room, -1)
      : null,
  onNext: control && room.queue.isNotEmpty
      ? () => _skip(room, 1)
      : null,
  onPlay: control && room.queue.isNotEmpty
      ? () => run(/* ... */)
      : null,
  onSeek: control && current != null && duration > 0
      ? (value) => run(/* ... */)
      : null,
)
```

### 步骤 5: 添加成员条（可选）

在播放区域下方添加成员头像条：

```dart
// 在播放区域后添加
if (!typing && expandedPlayer) ...[
  EnhancedRoomNowPlaying(/* ... */),
  
  // 添加成员条
  RoomMemberStrip(
    members: room.members.map((m) => RoomMember(
      name: m.name,
      isOwner: m.role == 'owner',
    )).toList(),
  ),
],
```

### 步骤 6: 使用新的队列卡片（可选）

替换队列列表项：

```dart
// 找到队列列表渲染（约 664-734 行）
for (var i = 0; i < room.queue.length; i++)
  ListTile(/* ... */)

// 替换为：
for (var i = 0; i < room.queue.length; i++)
  QueueTrackCard(
    track: QueueTrack(
      title: room.queue[i].track.title,
      artist: room.queue[i].track.artist,
      requestedBy: room.queue[i].requestedBy,
      coverUrl: snapshot?.queue
          .where((item) => item.roomItemId == room.queue[i].id)
          .firstOrNull
          ?.track
          .coverUrl,
    ),
    isPlaying: room.queue[i].id == current?.roomItemId,
    canOperate: enabled && (room.canControlPlayback || room.queue[i].requestedBy == '我'),
    onTap: control
        ? () => run(() => command('room.play', {
              'roomItemId': room.queue[i].id,
              'positionMs': 0,
            }))
        : null,
    onMenu: () => _showQueueItemMenu(room, i),
  )
```

### 步骤 7: 使用新的审批卡片（可选）

替换审批列表项：

```dart
// 找到审批列表渲染（约 737-777 行）
for (final request in room.requests)
  ListTile(/* ... */)

// 替换为：
for (final request in room.requests)
  ApprovalRequestCard(
    track: QueueTrack(
      title: request.track.title,
      artist: request.track.artist,
      requestedBy: request.requestedBy,
      coverUrl: request.track.coverUrl,
    ),
    requestedBy: request.requestedBy,
    isOwner: room.canControlPlayback,
    onApprove: () => run(() => command('room.request-review', {
          'requestId': request.id,
          'approve': true,
        })),
    onReject: () => run(() => command('room.request-review', {
          'requestId': request.id,
          'approve': false,
        })),
  )
```

## 音频功能实现

### 当前状态

音频服务 (`audio_service.dart`) 目前是模拟实现，包含：
- ✅ 接口定义完整
- ✅ 权限检查流程
- ✅ 文件上传流程
- ⚠️ 实际录音功能需要集成第三方库

### 实现真实录音功能

1. 添加依赖：

```yaml
dependencies:
  record: ^5.0.0
  just_audio: ^0.9.36
  permission_handler: ^11.0.1
```

2. 在 `audio_service.dart` 中取消注释相关代码：

```dart
// 取消注释
import 'package:record/record.dart';
final _audioRecorder = AudioRecorder();

import 'package:just_audio/just_audio.dart';
final _audioPlayer = AudioPlayer();
```

3. 实现文件上传：

```dart
Future<String> uploadVoiceFile(String filePath) async {
  // 实现上传逻辑，例如：
  final file = File(filePath);
  final bytes = await file.readAsBytes();
  
  // 上传到服务器
  final response = await http.post(
    Uri.parse('https://your-server.com/upload'),
    body: bytes,
  );
  
  // 返回服务器URL
  return jsonDecode(response.body)['url'];
}
```

## 测试建议

### 单元测试

创建测试文件 `test/features/together/chat_state_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/together/application/chat_state.dart';

void main() {
  test('添加文字消息', () {
    final container = ProviderContainer();
    final notifier = container.read(chatMessagesProvider('room1').notifier);
    
    notifier.addTextMessage('用户A', '你好');
    
    final messages = container.read(chatMessagesProvider('room1'));
    expect(messages.length, 1);
    expect(messages[0].content, '你好');
    expect(messages[0].senderName, '用户A');
  });
  
  test('添加语音消息', () {
    final container = ProviderContainer();
    final notifier = container.read(chatMessagesProvider('room1').notifier);
    
    notifier.addVoiceMessage('用户B', 'voice_url', 5);
    
    final messages = container.read(chatMessagesProvider('room1'));
    expect(messages.length, 1);
    expect(messages[0].type, ChatMessageType.voice);
    expect(messages[0].durationSeconds, 5);
  });
}
```

### Widget 测试

创建测试文件 `test/features/together/chat_components_test.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noramusic/features/together/presentation/chat_components.dart';

void main() {
  testWidgets('文字消息气泡显示正确', (tester) async {
    final message = ChatMessage(
      id: '1',
      senderName: '用户A',
      type: ChatMessageType.text,
      content: '测试消息',
      timestamp: DateTime.now(),
    );
    
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TextChatBubble(message: message),
      ),
    ));
    
    expect(find.text('测试消息'), findsOneWidget);
    expect(find.text('用户A'), findsOneWidget);
  });
}
```

## 性能优化建议

### 1. 消息列表优化

如果消息数量很大，使用 `ListView.builder` 而不是 `ListView`：

```dart
ListView.builder(
  controller: _scrollController,
  itemCount: messages.length,
  itemBuilder: (context, index) {
    final message = messages[index];
    // ... 返回消息组件
  },
)
```

### 2. 图片缓存

使用 `cached_network_image` 缓存表情包和封面：

```yaml
dependencies:
  cached_network_image: ^3.3.0
```

```dart
CachedNetworkImage(
  imageUrl: message.content,
  placeholder: (context, url) => CircularProgressIndicator(),
  errorWidget: (context, url, error) => Icon(Icons.error),
)
```

### 3. 状态持久化

使用 `shared_preferences` 保存收藏的表情包：

```dart
class FavoriteStickersNotifier extends StateNotifier<List<String>> {
  FavoriteStickersNotifier() : super([]) {
    _loadFavorites();
  }
  
  Future<void> _loadFavorites() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('favorite_stickers') ?? [];
    state = saved;
  }
  
  Future<void> add(String stickerUrl) async {
    if (!state.contains(stickerUrl)) {
      state = [...state, stickerUrl];
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('favorite_stickers', state);
    }
  }
}
```

## 故障排查

### 问题1: 录音权限被拒绝

确保在 `AndroidManifest.xml` 和 `Info.plist` 中添加权限：

**Android** (`android/app/src/main/AndroidManifest.xml`):
```xml
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />
```

**iOS** (`ios/Runner/Info.plist`):
```xml
<key>NSMicrophoneUsageDescription</key>
<string>需要录音权限以发送语音消息</string>
```

### 问题2: 表情包选择器不显示

检查 `_showEmojiPicker` 状态是否正确切换：

```dart
// 确保状态更新
setState(() => _showEmojiPicker = !_showEmojiPicker);

// 或者在点击表情时隐藏键盘
if (!_showEmojiPicker) {
  FocusScope.of(context).unfocus();
}
```

### 问题3: 语音消息播放不了

检查音频文件格式和URL是否有效：

```dart
try {
  await _audioPlayer.setUrl(voiceUrl);
  await _audioPlayer.play();
} catch (e) {
  print('播放失败: $e');
  // 显示错误提示
}
```

## 下一步改进

1. **实时同步**：集成 WebSocket 实现消息实时推送
2. **消息通知**：添加本地通知提醒新消息
3. **消息撤回**：支持撤回已发送的消息
4. **@提及功能**：支持 @某个成员
5. **富文本消息**：支持粗体、链接等格式
6. **消息搜索**：添加聊天记录搜索功能
7. **消息转发**：支持转发消息到其他房间

## 参考资料

- [Flutter Riverpod 官方文档](https://riverpod.dev/)
- [record 录音库文档](https://pub.dev/packages/record)
- [just_audio 播放库文档](https://pub.dev/packages/just_audio)
- [NoraMusic 设计文档](../../../docs/一起听页面UI设计方案.md)

## 联系方式

如有问题或建议，请查看项目文档或提交 Issue。
