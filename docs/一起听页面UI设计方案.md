# 一起听页面 UI 设计方案

## 目录
1. [设计原则](#设计原则)
2. [页面架构](#页面架构)
3. [房间入口页](#房间入口页)
4. [房间主页](#房间主页)
5. [队列标签页](#队列标签页)
6. [审批标签页](#审批标签页)
7. [聊天标签页](#聊天标签页)
8. [点歌弹窗](#点歌弹窗)
9. [邀请弹窗](#邀请弹窗)
10. [房间设置页](#房间设置页)
11. [视觉规范](#视觉规范)

---

## 设计原则

### 核心价值
- **沉浸式共享**：让用户专注于音乐和社交，降低操作复杂度
- **实时反馈**：所有操作和状态变化都有即时的视觉反馈
- **层次清晰**：信息密度高但结构分明，重要信息突出
- **情感化设计**：通过动效和颜色传达房间氛围

### 设计策略
1. **渐进式信息披露**：默认展示核心功能，高级功能按需展开
2. **一致的交互语言**：与 NoraMusic 整体设计系统保持一致
3. **状态可见性**：连接状态、播放状态、权限状态始终可见
4. **容错性**：网络问题、权限限制等异常场景有友好提示

---

## 页面架构

```
一起听功能页面树
├── RoomEntryPage (创建/加入房间)
├── RecentRoomsPage (最近房间列表)
└── RoomPage (房间主页)
    ├── 播放区域 (可折叠)
    │   ├── 封面和播放信息
    │   ├── 播放控制条
    │   └── 本机同步状态
    ├── 成员条
    ├── 操作栏 (折叠/展开 + 点歌按钮)
    └── TabView (队列/审批/聊天)
        ├── 队列标签页
        ├── 审批标签页
        └── 聊天标签页
```

---

## 房间入口页

### 布局结构
```
┌─────────────────────────────┐
│  ← 返回        创建/加入房间  │
├─────────────────────────────┤
│                             │
│   [渐变装饰背景]             │
│                             │
│   🎵 图标                    │
│   标题文本                   │
│   描述文本                   │
│                             │
│   ┌───────────────────────┐ │
│   │ 房间名称/邀请码        │ │
│   └───────────────────────┘ │
│                             │
│   [权限选项] (创建时)        │
│   ☐ 双人房                   │
│   ☐ 显示访问码               │
│                             │
│   ┌───────────────────────┐ │
│   │ [粘贴邀请] (加入时)    │ │
│   └───────────────────────┘ │
│                             │
│   ┌───────────────────────┐ │
│   │ 🚀 创建/加入房间       │ │ ← NoraPrimaryButton
│   └───────────────────────┘ │
│                             │
│   云账号与服务器             │
│                             │
└─────────────────────────────┘
```

### 视觉细节

#### 背景装饰
- 使用 `LinearGradient` 从 `sourceActionGradient` 创建氛围感背景
- 顶部渐变区域高度 200-250dp
- 透明度 0.1-0.15，不干扰前景内容

#### 表单区域
- 输入框使用 `NoraThemeExtension` 的 `surface` 背景
- 边框颜色：`border` (默认) → `accent` (聚焦)
- 圆角：`NoraRadii.medium`
- 内边距：16dp 水平，14dp 垂直

#### 权限选项
```dart
// 创建房间时的权限选项卡片
Container(
  padding: EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: ext.surfaceVariant.withValues(alpha: 0.5),
    borderRadius: NoraRadii.medium,
    border: Border.all(color: ext.border),
  ),
  child: Column(
    children: [
      _PermissionRow(
        icon: Icons.people,
        title: '双人房',
        description: '仅两人在线，无需审批',
        value: duo,
        onChanged: (v) => setState(() => duo = v),
      ),
      Divider(height: 24, color: ext.border),
      _PermissionRow(
        icon: Icons.lock_outline,
        title: '访问码',
        description: '需要提供访问码才能加入',
        value: showCode,
        onChanged: (v) => setState(() => showCode = v),
      ),
    ],
  ),
)
```

#### 按钮状态
- **默认**：渐变背景（来自装饰容器），白色文字
- **加载中**：显示 `CircularProgressIndicator` + "处理中"文字
- **禁用**：降低不透明度至 0.5

---

## 房间主页

### 整体布局
```
┌─────────────────────────────┐
│ ← 房间名称       🔗 分享 ⚙️   │ ← AppBar
├─────────────────────────────┤
│                             │
│ [连接状态横幅] (离线时)       │
│                             │
│ ┌─────────────────────────┐ │
│ │  🎵 封面                 │ │
│ │  《歌曲名》              │ │
│ │  艺术家                  │ │
│ │  ━━●━━━━━━━ 2:15 / 4:30 │ │ ← 播放区域 (可折叠)
│ │  ⏮ ⏯ ⏭                  │ │
│ │  💚 本机正在跟随          │ │
│ └─────────────────────────┘ │
│                             │
│ [成员头像条]                 │
│ 👤 👤 👤                     │
│                             │
│ 🔽 [点歌]                   │ ← 操作栏
│                             │
├─────────────────────────────┤
│ 队列(5) | 审批(2) | 聊天     │ ← TabBar
├─────────────────────────────┤
│                             │
│ [标签页内容区域]             │
│                             │
│                             │
│                             │
└─────────────────────────────┘
```

### 播放区域设计

#### 封面和信息
```dart
// 主封面卡片
GlassCard(
  child: Column(
    children: [
      // 封面 (180x180)
      ClipRRect(
        borderRadius: NoraRadii.large,
        child: CoverImage(
          size: 180,
          image: coverUrl != null ? NetworkImage(coverUrl!) : null,
          title: title,
        ),
      ),
      SizedBox(height: 16),
      
      // 歌曲信息
      Text(
        title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ext.textPrimary,
        ),
        maxLines: 2,
        textAlign: TextAlign.center,
      ),
      SizedBox(height: 6),
      Text(
        artist,
        style: TextStyle(
          fontSize: 14,
          color: ext.textSecondary,
        ),
        maxLines: 1,
        textAlign: TextAlign.center,
      ),
    ],
  ),
)
```

#### 进度条
```dart
// 自定义进度条样式
Column(
  children: [
    // 时间显示
    Padding(
      padding: EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(_formatDuration(positionMs), style: timeStyle),
          Text(_formatDuration(durationMs), style: timeStyle),
        ],
      ),
    ),
    SizedBox(height: 8),
    
    // 进度滑块
    SliderTheme(
      data: SliderThemeData(
        trackHeight: 4,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
        activeTrackColor: ext.accent,
        inactiveTrackColor: ext.surfaceVariant,
        thumbColor: ext.accent,
      ),
      child: Slider(
        value: positionMs.toDouble(),
        max: durationMs > 0 ? durationMs.toDouble() : 1,
        onChanged: onSeek,
      ),
    ),
  ],
)
```

#### 播放控制
```dart
// 播放控制按钮组
Row(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    _CircleButton(
      icon: Icons.skip_previous,
      size: 48,
      iconSize: 28,
      onPressed: onPrevious,
    ),
    SizedBox(width: 20),
    _CircleButton(
      icon: playing ? Icons.pause : Icons.play_arrow,
      size: 64,
      iconSize: 36,
      primary: true, // 使用 accent 渐变背景
      onPressed: onPlay,
    ),
    SizedBox(width: 20),
    _CircleButton(
      icon: Icons.skip_next,
      size: 48,
      iconSize: 28,
      onPressed: onNext,
    ),
  ],
)

// 圆形按钮组件
class _CircleButton extends StatelessWidget {
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: primary 
          ? LinearGradient(colors: ext.sourceActionGradient)
          : null,
        color: primary ? null : ext.surfaceVariant,
        boxShadow: primary ? [
          BoxShadow(
            color: ext.accent.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ] : null,
      ),
      child: IconButton(
        icon: Icon(icon, size: iconSize),
        color: primary ? Colors.white : ext.textPrimary,
        onPressed: onPressed,
      ),
    );
  }
}
```

#### 本机同步状态
```dart
// 同步状态指示器
Container(
  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  decoration: BoxDecoration(
    color: follower.error != null
      ? ext.error.withValues(alpha: 0.1)
      : ext.accent.withValues(alpha: 0.08),
    borderRadius: NoraRadii.small,
    border: Border.all(
      color: follower.error != null
        ? ext.error.withValues(alpha: 0.3)
        : ext.accent.withValues(alpha: 0.2),
    ),
  ),
  child: Row(
    children: [
      Icon(
        follower.error != null ? Icons.error_outline : Icons.sync,
        size: 18,
        color: follower.error != null ? ext.error : ext.accent,
      ),
      SizedBox(width: 8),
      Expanded(
        child: Text(
          statusText,
          style: TextStyle(
            fontSize: 13,
            color: ext.textSecondary,
          ),
        ),
      ),
      if (follower.error != null)
        NoraIconButton(
          icon: Icons.refresh,
          tooltip: '重试',
          onPressed: follower.retry,
        ),
    ],
  ),
)
```

### 成员条设计
```dart
// 横向滚动的成员头像条
Container(
  height: 64,
  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  child: ListView.separated(
    scrollDirection: Axis.horizontal,
    itemCount: members.length,
    separatorBuilder: (_, __) => SizedBox(width: 12),
    itemBuilder: (context, index) {
      final member = members[index];
      return Column(
        children: [
          // 头像
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: _memberGradient(member.name),
              ),
              border: member.isOwner
                ? Border.all(color: ext.accent, width: 2)
                : null,
            ),
            child: Center(
              child: Text(
                member.name[0].toUpperCase(),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SizedBox(height: 4),
          // 名称
          Text(
            member.name,
            style: TextStyle(
              fontSize: 10,
              color: ext.textSecondary,
            ),
            maxLines: 1,
          ),
        ],
      );
    },
  ),
)
```

### 操作栏设计
```dart
// 折叠/展开 + 点歌操作栏
Container(
  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  decoration: BoxDecoration(
    color: ext.surface,
    border: Border(
      bottom: BorderSide(color: ext.border, width: 1),
    ),
  ),
  child: Row(
    children: [
      NoraIconButton(
        icon: expandedPlayer ? Icons.unfold_less : Icons.unfold_more,
        tooltip: expandedPlayer ? '收起播放区' : '展开播放区',
        onPressed: () => setState(() => expandedPlayer = !expandedPlayer),
      ),
      Spacer(),
      NoraSecondaryButton(
        label: '点歌',
        icon: Icons.add,
        onPressed: () => _showSongPicker(context),
      ),
    ],
  ),
)
```

---

## 队列标签页

### 布局结构
```
┌─────────────────────────────┐
│ 🎵 正在播放                  │ ← 当前播放项（高亮）
│ 《歌曲名》                   │
│ 艺术家 · 点歌人               │   ⋮ (菜单)
├─────────────────────────────┤
│ 🎵 下一首                    │
│ 《歌曲名》                   │
│ 艺术家 · 点歌人               │   ⋮
├─────────────────────────────┤
│ 🎵                          │
│ 《歌曲名》                   │
│ 艺术家 · 点歌人               │   ⋮
└─────────────────────────────┘
```

### 歌曲卡片设计
```dart
// 队列中的歌曲卡片
AnimatedListItem(
  child: Container(
    margin: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: isPlaying 
        ? ext.accent.withValues(alpha: 0.1)
        : ext.surface,
      borderRadius: NoraRadii.medium,
      border: Border.all(
        color: isPlaying
          ? ext.accent.withValues(alpha: 0.3)
          : ext.border.withValues(alpha: 0.5),
      ),
    ),
    child: ListTile(
      leading: Stack(
        alignment: Alignment.center,
        children: [
          RoomArtwork(size: 48, url: track.coverUrl),
          if (isPlaying)
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: NoraRadii.small,
                color: Colors.black.withValues(alpha: 0.5),
              ),
              child: Icon(
                Icons.volume_up,
                color: Colors.white,
                size: 20,
              ),
            ),
        ],
      ),
      title: Text(
        track.title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w600,
          color: isPlaying ? ext.accent : ext.textPrimary,
        ),
        maxLines: 1,
      ),
      subtitle: Text(
        '${track.artist} · $requestedBy 点歌',
        style: TextStyle(
          fontSize: 12,
          color: ext.textSecondary,
        ),
        maxLines: 1,
      ),
      trailing: PopupMenuButton(
        icon: Icon(Icons.more_vert, color: ext.textSecondary),
        enabled: canOperate,
        itemBuilder: (_) => [
          if (canMove)
            PopupMenuItem(
              value: 'move',
              child: Row(
                children: [
                  Icon(Icons.arrow_upward, size: 18),
                  SizedBox(width: 8),
                  Text('上移'),
                ],
              ),
            ),
          PopupMenuItem(
            value: 'remove',
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 18),
                SizedBox(width: 8),
                Text('移除'),
              ],
            ),
          ),
        ],
      ),
      onTap: canPlay ? () => _playItem(item) : null,
    ),
  ),
)
```

### 空状态
```dart
// 队列为空时的占位
RoomEmptyState(
  icon: Icons.queue_music,
  title: '队列还是空的',
  description: '点击右上角「点歌」按钮添加歌曲',
)

class RoomEmptyState extends StatelessWidget {
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 64,
              color: ext.textSecondary.withValues(alpha: 0.5),
            ),
            SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ext.textSecondary,
              ),
            ),
            if (description != null) ...[
              SizedBox(height: 8),
              Text(
                description!,
                style: TextStyle(
                  fontSize: 13,
                  color: ext.textSecondary.withValues(alpha: 0.7),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
```

---

## 审批标签页

### 布局结构
```
┌─────────────────────────────┐
│ 🎵 《歌曲名》                │
│ 艺术家                       │
│ 👤 用户名 · 待审批           │   ✓  ✕
├─────────────────────────────┤
│ 🎵 《歌曲名》                │
│ 艺术家                       │
│ 👤 用户名 · 待审批           │   ✓  ✕
└─────────────────────────────┘
```

### 审批卡片设计
```dart
// 待审批的点歌请求卡片
Container(
  margin: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
  padding: EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: ext.surfaceVariant.withValues(alpha: 0.5),
    borderRadius: NoraRadii.medium,
    border: Border.all(color: ext.border),
  ),
  child: Row(
    children: [
      // 封面
      RoomArtwork(size: 56, url: request.track.coverUrl),
      SizedBox(width: 12),
      
      // 信息区域
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.track.title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ext.textPrimary,
              ),
              maxLines: 1,
            ),
            SizedBox(height: 4),
            Text(
              request.track.artist,
              style: TextStyle(
                fontSize: 12,
                color: ext.textSecondary,
              ),
              maxLines: 1,
            ),
            SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.person_outline, size: 14, color: ext.textSecondary),
                SizedBox(width: 4),
                Text(
                  '${request.requestedBy} 点歌',
                  style: TextStyle(
                    fontSize: 11,
                    color: ext.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      
      // 审批按钮（仅房主可见）
      if (isOwner) ...[
        SizedBox(width: 12),
        Column(
          children: [
            // 同意按钮
            _ApprovalButton(
              icon: Icons.check,
              color: ext.success,
              tooltip: '同意',
              onPressed: () => _approve(request.id, true),
            ),
            SizedBox(height: 8),
            // 拒绝按钮
            _ApprovalButton(
              icon: Icons.close,
              color: ext.error,
              tooltip: '拒绝',
              onPressed: () => _approve(request.id, false),
            ),
          ],
        ),
      ],
    ],
  ),
)

// 审批按钮组件
class _ApprovalButton extends StatelessWidget {
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20),
        color: color,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}
```

---

## 聊天标签页

### 布局结构
```
┌─────────────────────────────┐
│ ┌───────────────────┐       │ ← 文字消息
│ │ 👤 用户名          │       │
│ │ 消息内容           │       │
│ │ 12:34             │       │
│ └───────────────────┘       │
│                             │
│       ┌───────────────────┐ │ ← 语音消息
│       │          我 👤    │ │
│       │      🎤 3" ▶      │ │
│       │             12:35│ │
│       └───────────────────┘ │
│                             │
│ ┌───────────────────┐       │ ← 表情包消息
│ │ 👤 用户名          │       │
│ │     [表情图片]     │       │
│ │ 12:36             │       │
│ └───────────────────┘       │
├─────────────────────────────┤
│ 😀 | ┌─────────────┐ | 🎤📤 │ ← 输入栏
│    | │ 说点什么…    │ |     │
│    | └─────────────┘ |     │
└─────────────────────────────┘
     ↑                   ↑  ↑
  表情包  文字输入    语音 发送
```

### 消息气泡设计
```dart
// 聊天消息气泡
class RoomChatBubble extends StatelessWidget {
  const RoomChatBubble({super.key, required this.message});
  final RoomMessage message;
  
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isMe = message.senderName == '我';
    
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment: isMe 
          ? MainAxisAlignment.end 
          : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            // 头像（其他人）
            _Avatar(name: message.senderName, size: 32),
            SizedBox(width: 8),
          ],
          
          // 消息内容
          Flexible(
            child: Column(
              crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
              children: [
                // 发送者名称
                if (!isMe)
                  Padding(
                    padding: EdgeInsets.only(left: 12, bottom: 4),
                    child: Text(
                      message.senderName,
                      style: TextStyle(
                        fontSize: 11,
                        color: ext.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                
                // 消息气泡
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isMe
                      ? ext.accent
                      : ext.surfaceVariant,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(isMe ? 16 : 4),
                      topRight: Radius.circular(isMe ? 4 : 16),
                      bottomLeft: Radius.circular(16),
                      bottomRight: Radius.circular(16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    message.text,
                    style: TextStyle(
                      fontSize: 14,
                      color: isMe ? Colors.white : ext.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
                
                // 时间戳
                Padding(
                  padding: EdgeInsets.only(
                    left: isMe ? 0 : 12,
                    right: isMe ? 12 : 0,
                    top: 4,
                  ),
                  child: Text(
                    _formatTime(message.timestamp),
                    style: TextStyle(
                      fontSize: 10,
                      color: ext.textSecondary.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          if (isMe) ...[
            SizedBox(width: 8),
            // 头像（自己）
            _Avatar(name: '我', size: 32),
          ],
        ],
      ),
    );
  }
}

// 头像组件
class _Avatar extends StatelessWidget {
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: _generateGradient(name),
        ),
      ),
      child: Center(
        child: Text(
          name[0].toUpperCase(),
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
```

### 语音消息设计

#### 语音气泡布局
```dart
// 语音消息气泡
class VoiceChatBubble extends StatelessWidget {
  const VoiceChatBubble({
    super.key,
    required this.message,
    required this.isMe,
  });
  
  final VoiceMessage message;
  final bool isMe;
  
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isMe ? ext.accent : ext.surfaceVariant,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(isMe ? 16 : 4),
          topRight: Radius.circular(isMe ? 4 : 16),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 播放按钮
          GestureDetector(
            onTap: () => _togglePlayback(message.id),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isMe 
                  ? Colors.white.withValues(alpha: 0.2)
                  : ext.accent.withValues(alpha: 0.15),
              ),
              child: Icon(
                message.isPlaying ? Icons.pause : Icons.play_arrow,
                color: isMe ? Colors.white : ext.accent,
                size: 20,
              ),
            ),
          ),
          
          SizedBox(width: 12),
          
          // 波形动画
          if (message.isPlaying)
            _VoiceWaveform(
              color: isMe ? Colors.white : ext.accent,
              width: 80,
            )
          else
            // 时长显示
            Row(
              children: [
                Icon(
                  Icons.graphic_eq,
                  size: 16,
                  color: isMe 
                    ? Colors.white.withValues(alpha: 0.8)
                    : ext.textSecondary,
                ),
                SizedBox(width: 6),
                Text(
                  '${message.durationSeconds}"',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isMe ? Colors.white : ext.textPrimary,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// 语音波形动画组件
class _VoiceWaveform extends StatefulWidget {
  const _VoiceWaveform({required this.color, required this.width});
  final Color color;
  final double width;
  
  @override
  State<_VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<_VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: Duration(milliseconds: 1000),
      vsync: this,
    )..repeat();
  }
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return SizedBox(
          width: widget.width,
          height: 20,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(5, (index) {
              final offset = (index * 0.2) + _controller.value;
              final height = 4 + (sin(offset * pi * 2) * 8).abs();
              return Container(
                width: 3,
                height: height,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
```

#### 语音录制界面
```dart
// 长按录制语音界面
class VoiceRecordingOverlay extends StatelessWidget {
  const VoiceRecordingOverlay({
    super.key,
    required this.duration,
    required this.isCancelling,
  });
  
  final Duration duration;
  final bool isCancelling;
  
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    
    return Container(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Container(
          padding: EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: NoraRadii.large,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 录制图标和波形
              Stack(
                alignment: Alignment.center,
                children: [
                  // 脉冲动画背景
                  _PulseAnimation(
                    color: isCancelling ? ext.error : ext.accent,
                  ),
                  
                  // 麦克风图标
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCancelling ? ext.error : ext.accent,
                    ),
                    child: Icon(
                      Icons.mic,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ],
              ),
              
              SizedBox(height: 24),
              
              // 时长显示
              Text(
                _formatDuration(duration),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  color: ext.textPrimary,
                ),
              ),
              
              SizedBox(height: 16),
              
              // 提示文字
              Text(
                isCancelling ? '松开取消发送' : '松开发送，上滑取消',
                style: TextStyle(
                  fontSize: 13,
                  color: isCancelling ? ext.error : ext.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 脉冲动画组件
class _PulseAnimation extends StatefulWidget {
  const _PulseAnimation({required this.color});
  final Color color;
  
  @override
  State<_PulseAnimation> createState() => _PulseAnimationState();
}

class _PulseAnimationState extends State<_PulseAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: Duration(milliseconds: 1500),
      vsync: this,
    )..repeat();
    
    _animation = Tween<double>(begin: 64, end: 100).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
  }
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: _animation.value,
          height: _animation.value,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(
              alpha: 0.3 * (1 - _controller.value),
            ),
          ),
        );
      },
    );
  }
}
```

### 表情包功能设计

#### 表情包选择器
```dart
// 表情包选择器底部弹窗
class EmojiStickerPicker extends StatefulWidget {
  const EmojiStickerPicker({super.key, required this.onSelected});
  final Function(EmojiSticker) onSelected;
  
  @override
  State<EmojiStickerPicker> createState() => _EmojiStickerPickerState();
}

class _EmojiStickerPickerState extends State<EmojiStickerPicker>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }
  
  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    
    return Container(
      height: 320,
      decoration: BoxDecoration(
        color: ext.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(
        children: [
          // 拖动条
          Container(
            margin: EdgeInsets.symmetric(vertical: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: ext.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          
          // 标签栏
          TabBar(
            controller: _tabController,
            labelColor: ext.accent,
            unselectedLabelColor: ext.textSecondary,
            indicatorColor: ext.accent,
            tabs: [
              Tab(icon: Icon(Icons.emoji_emotions), text: 'Emoji'),
              Tab(icon: Icon(Icons.gif_box), text: '表情包'),
              Tab(icon: Icon(Icons.star), text: '收藏'),
            ],
          ),
          
          // 内容区域
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _EmojiGrid(),
                _StickerGrid(),
                _FavoriteGrid(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Emoji 网格
class _EmojiGrid extends StatelessWidget {
  static const _commonEmojis = [
    '😀', '😃', '😄', '😁', '😆', '😅', '🤣', '😂',
    '🙂', '🙃', '😉', '😊', '😇', '🥰', '😍', '🤩',
    '😘', '😗', '😚', '😙', '😋', '😛', '😜', '🤪',
    '😝', '🤑', '🤗', '🤭', '🤫', '🤔', '🤐', '🤨',
    '😐', '😑', '😶', '😏', '😒', '🙄', '😬', '🤥',
    '😌', '😔', '😪', '🤤', '😴', '😷', '🤒', '🤕',
    '🥳', '🥺', '🥹', '😭', '😢', '😥', '😰', '😨',
    '😱', '😖', '😣', '😞', '😓', '😩', '😫', '🥱',
    '👍', '👎', '👏', '🙌', '👐', '🤝', '🙏', '✌️',
    '🤞', '🤟', '🤘', '🤙', '💪', '🦾', '✍️', '🤳',
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
    '💔', '❣️', '💕', '💞', '💓', '💗', '💖', '💘',
  ];
  
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: _commonEmojis.length,
      itemBuilder: (context, index) {
        return InkWell(
          onTap: () {
            Navigator.pop(context);
            // 这里应该调用 onSelected 回调
          },
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(
              _commonEmojis[index],
              style: TextStyle(fontSize: 28),
            ),
          ),
        );
      },
    );
  }
}

// 表情包网格
class _StickerGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    
    // 示例表情包数据
    final stickers = List.generate(20, (i) => 'sticker_$i');
    
    return GridView.builder(
      padding: EdgeInsets.all(12),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: stickers.length,
      itemBuilder: (context, index) {
        return GestureDetector(
          onTap: () {
            Navigator.pop(context);
            // 发送表情包
          },
          child: Container(
            decoration: BoxDecoration(
              color: ext.surfaceVariant,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: Center(
              child: Icon(
                Icons.image,
                size: 48,
                color: ext.textSecondary.withValues(alpha: 0.5),
              ),
            ),
          ),
        );
      },
    );
  }
}

// 收藏表情包网格
class _FavoriteGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.star_border,
            size: 64,
            color: ext.textSecondary.withValues(alpha: 0.3),
          ),
          SizedBox(height: 16),
          Text(
            '暂无收藏的表情',
            style: TextStyle(
              fontSize: 14,
              color: ext.textSecondary,
            ),
          ),
          SizedBox(height: 8),
          Text(
            '长按表情包可添加到收藏',
            style: TextStyle(
              fontSize: 12,
              color: ext.textSecondary.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}
```

#### 表情包消息气泡
```dart
// 表情包消息显示
class StickerChatBubble extends StatelessWidget {
  const StickerChatBubble({
    super.key,
    required this.message,
    required this.isMe,
  });
  
  final StickerMessage message;
  final bool isMe;
  
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () => _showStickerActions(context, message),
      child: Container(
        constraints: BoxConstraints(maxWidth: 200, maxHeight: 200),
        child: ClipRRect(
          borderRadius: NoraRadii.medium,
          child: Image.network(
            message.stickerUrl,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                width: 120,
                height: 120,
                color: NoraThemeExtension.of(context).surfaceVariant,
                child: Center(
                  child: CircularProgressIndicator(
                    value: loadingProgress.expectedTotalBytes != null
                      ? loadingProgress.cumulativeBytesLoaded /
                          loadingProgress.expectedTotalBytes!
                      : null,
                  ),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: NoraThemeExtension.of(context).surfaceVariant,
                  borderRadius: NoraRadii.medium,
                ),
                child: Icon(
                  Icons.broken_image,
                  size: 48,
                  color: NoraThemeExtension.of(context).textSecondary,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
  
  void _showStickerActions(BuildContext context, StickerMessage message) {
    final ext = NoraThemeExtension.of(context);
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.star, color: ext.accent),
              title: Text('收藏表情'),
              onTap: () {
                Navigator.pop(context);
                // 添加到收藏
              },
            ),
            ListTile(
              leading: Icon(Icons.download, color: ext.textPrimary),
              title: Text('保存到相册'),
              onTap: () {
                Navigator.pop(context);
                // 保存图片
              },
            ),
          ],
        ),
      ),
    );
  }
}
```

### 输入栏设计（增强版）
```dart
// 增强的聊天输入栏（支持文字、语音、表情包）
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.onSendText,
    required this.onSendVoice,
    required this.onSendSticker,
  });
  
  final Function(String) onSendText;
  final Function(String voiceUrl, int durationSeconds) onSendVoice;
  final Function(String stickerUrl) onSendSticker;
  
  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _controller = TextEditingController();
  bool _isRecording = false;
  bool _showEmojiPicker = false;
  DateTime? _recordStartTime;
  Offset? _initialTouchPosition;
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final hasText = _controller.text.trim().isNotEmpty;
    
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 表情包选择器
        if (_showEmojiPicker)
          EmojiStickerPicker(
            onSelected: (sticker) {
              widget.onSendSticker(sticker.url);
              setState(() => _showEmojiPicker = false);
            },
          ),
        
        // 输入栏
        Container(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: BoxDecoration(
            color: ext.surface,
            border: Border(top: BorderSide(color: ext.border)),
          ),
          child: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // 表情包按钮
                NoraIconButton(
                  icon: _showEmojiPicker 
                    ? Icons.keyboard 
                    : Icons.emoji_emotions_outlined,
                  tooltip: _showEmojiPicker ? '键盘' : '表情',
                  onPressed: () {
                    setState(() => _showEmojiPicker = !_showEmojiPicker);
                    if (!_showEmojiPicker) {
                      FocusScope.of(context).requestFocus(FocusNode());
                    }
                  },
                ),
                
                SizedBox(width: 8),
                
                // 输入框或语音按钮
                Expanded(
                  child: hasText || _showEmojiPicker
                    ? Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: ext.surfaceVariant,
                          borderRadius: NoraRadii.large,
                          border: Border.all(color: ext.border),
                        ),
                        child: TextField(
                          controller: _controller,
                          maxLength: 500,
                          maxLines: 4,
                          minLines: 1,
                          style: TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            hintText: '说点什么…',
                            border: InputBorder.none,
                            counterText: '',
                            contentPadding: EdgeInsets.symmetric(
                              vertical: 8,
                            ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      )
                    : GestureDetector(
                        onLongPressStart: _startRecording,
                        onLongPressMoveUpdate: _updateRecording,
                        onLongPressEnd: (_) => _stopRecording(false),
                        onLongPressCancel: () => _stopRecording(true),
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: _isRecording 
                              ? ext.accent.withValues(alpha: 0.15)
                              : ext.surfaceVariant,
                            borderRadius: NoraRadii.large,
                            border: Border.all(
                              color: _isRecording 
                                ? ext.accent 
                                : ext.border,
                            ),
                          ),
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.mic,
                                  color: _isRecording 
                                    ? ext.accent 
                                    : ext.textSecondary,
                                  size: 20,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  _isRecording ? '录音中...' : '按住说话',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: _isRecording 
                                      ? ext.accent 
                                      : ext.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                ),
                
                SizedBox(width: 8),
                
                // 发送按钮
                AnimatedContainer(
                  duration: Duration(milliseconds: 200),
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasText
                      ? LinearGradient(colors: ext.sourceActionGradient)
                      : null,
                    color: hasText ? null : ext.surfaceVariant,
                  ),
                  child: IconButton(
                    icon: Icon(Icons.send, size: 20),
                    color: hasText ? Colors.white : ext.textSecondary,
                    tooltip: '发送',
                    onPressed: hasText ? _sendTextMessage : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
  
  void _startRecording(LongPressStartDetails details) {
    setState(() {
      _isRecording = true;
      _recordStartTime = DateTime.now();
      _initialTouchPosition = details.globalPosition;
    });
    // TODO: 开始录音
  }
  
  void _updateRecording(LongPressMoveUpdateDetails details) {
    if (_initialTouchPosition == null) return;
    
    final dy = details.globalPosition.dy - _initialTouchPosition!.dy;
    // 向上滑动超过 80dp 视为取消
    if (dy < -80) {
      setState(() => _isRecording = false);
    }
  }
  
  void _stopRecording(bool cancelled) {
    if (!_isRecording && _recordStartTime == null) return;
    
    final duration = DateTime.now().difference(_recordStartTime!);
    setState(() {
      _isRecording = false;
      _recordStartTime = null;
      _initialTouchPosition = null;
    });
    
    // 录音时长小于1秒视为无效
    if (duration.inSeconds < 1) {
      _showToast('录音时间太短');
      return;
    }
    
    if (!cancelled) {
      // TODO: 发送语音
      widget.onSendVoice('voice_url', duration.inSeconds);
    }
  }
  
  void _sendTextMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    
    widget.onSendText(text);
    _controller.clear();
    setState(() {});
  }
  
  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(seconds: 1),
      ),
    );
  }
}
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: ext.sourceActionGradient,
            ),
          ),
          child: IconButton(
            icon: Icon(Icons.send, size: 20),
            color: Colors.white,
            tooltip: '发送',
            onPressed: enabled ? _sendMessage : null,
          ),
        ),
      ],
    ),
  ),
)
```

---

## 点歌弹窗

### 布局结构
```
┌─────────────────────────────┐
│ 点歌              ✕ 关闭     │
├─────────────────────────────┤
│ ┌─────────────────────┐  🔍 │ ← 搜索栏
│ │ 搜索歌曲…            │     │
│ └─────────────────────┘     │
│                             │
│ [酷我] [QQ音乐] [网易云]      │ ← 音源选择
│                             │
├─────────────────────────────┤
│ 🎵 《搜索结果1》             │ ← 搜索结果列表
│ 艺术家                  [+] │
├─────────────────────────────┤
│ 🎵 《搜索结果2》             │
│ 艺术家                  [+] │
├─────────────────────────────┤
│ 🎵 《搜索结果3》             │
│ 艺术家                  [+] │
└─────────────────────────────┘
```

### 搜索栏设计
```dart
// 点歌搜索区域
Column(
  children: [
    // 标题栏
    Padding(
      padding: EdgeInsets.all(16),
      child: Row(
        children: [
          Text(
            '点歌',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          Spacer(),
          NoraIconButton(
            icon: Icons.close,
            tooltip: '关闭',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    ),
    
    // 搜索框
    Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: ext.surfaceVariant,
                borderRadius: NoraRadii.medium,
                border: Border.all(color: ext.border),
              ),
              child: TextField(
                controller: query,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: '搜索歌曲、歌手…',
                  border: InputBorder.none,
                  icon: Icon(Icons.search, color: ext.textSecondary),
                ),
                onSubmitted: (_) => _search(),
              ),
            ),
          ),
          SizedBox(width: 8),
          NoraSecondaryButton(
            label: '搜索',
            onPressed: _search,
          ),
        ],
      ),
    ),
    
    SizedBox(height: 16),
    
    // 音源切换
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final src in ['kw', 'qq', 'wy'])
            Padding(
              padding: EdgeInsets.only(right: 8),
              child: SourceChip(
                source: src,
                selected: source == src,
                onTap: () => setState(() => source = src),
              ),
            ),
        ],
      ),
    ),
    
    Divider(height: 32, color: ext.border),
  ],
)
```

### 搜索结果设计
```dart
// 搜索结果列表项
ListTile(
  leading: RoomArtwork(size: 48, url: track.coverUrl),
  title: Text(
    track.title,
    style: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    ),
    maxLines: 1,
  ),
  subtitle: Text(
    track.artist,
    style: TextStyle(
      fontSize: 12,
      color: ext.textSecondary,
    ),
    maxLines: 1,
  ),
  trailing: Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        colors: ext.sourceActionGradient,
      ),
    ),
    child: IconButton(
      icon: Icon(Icons.add, size: 18),
      color: Colors.white,
      tooltip: '点歌',
      onPressed: () => _requestSong(track),
    ),
  ),
  onTap: () => _requestSong(track),
)
```

---

## 邀请弹窗

### 布局结构
```
┌─────────────────────────────┐
│ 邀请好友              ✕ 关闭 │
├─────────────────────────────┤
│                             │
│ ┌───────────────────────┐   │
│ │  🔗                   │   │ ← 邀请码卡片
│ │  ABCD-1234           │   │
│ │  有效期至 12/31 23:59 │   │
│ └───────────────────────┘   │
│                             │
│ ┌───────────────────────┐   │
│ │ 📋 复制邀请链接       │   │ ← NoraPrimaryButton
│ └───────────────────────┘   │
│                             │
│ ┌───────────────────────┐   │
│ │ 🔗 分享邀请           │   │ ← NoraSecondaryButton
│ └───────────────────────┘   │
│                             │
│ 💡 提示：邀请链接包含房间ID   │
│    和访问码，请谨慎分享      │
│                             │
└─────────────────────────────┘
```

### 邀请码卡片设计
```dart
// 邀请码展示卡片
Container(
  margin: EdgeInsets.all(16),
  padding: EdgeInsets.all(24),
  decoration: BoxDecoration(
    gradient: LinearGradient(
      colors: [
        ext.accent.withValues(alpha: 0.15),
        ext.accentSecondary.withValues(alpha: 0.15),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: NoraRadii.large,
    border: Border.all(
      color: ext.accent.withValues(alpha: 0.3),
      width: 1.5,
    ),
  ),
  child: Column(
    children: [
      // 链接图标
      Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: ext.sourceActionGradient,
          ),
        ),
        child: Icon(
          Icons.link,
          size: 28,
          color: Colors.white,
        ),
      ),
      
      SizedBox(height: 16),
      
      // 邀请码
      SelectableText(
        invitationCode,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace',
          letterSpacing: 2,
          color: ext.textPrimary,
        ),
      ),
      
      SizedBox(height: 8),
      
      // 有效期
      Text(
        '有效期至 ${_formatExpiry(expiry)}',
        style: TextStyle(
          fontSize: 12,
          color: ext.textSecondary,
        ),
      ),
    ],
  ),
)
```

---

## 房间设置页

### 布局结构
```
┌─────────────────────────────┐
│ ← 房间设置                   │
├─────────────────────────────┤
│ 基本信息                     │
├─────────────────────────────┤
│ 房间名称                     │
│ 我的房间            [编辑]   │
├─────────────────────────────┤
│ 房间ID                       │
│ abc123              [复制]   │
├─────────────────────────────┤
│ 房间类型                     │
│ 多人房                       │
├─────────────────────────────┤
│                             │
│ 权限设置                     │
├─────────────────────────────┤
│ 点歌审批                  ○  │ ← Switch
├─────────────────────────────┤
│ 访问码                    ●  │
├─────────────────────────────┤
│                             │
│ 成员管理                     │
├─────────────────────────────┤
│ 👤 用户1 (房主)              │
├─────────────────────────────┤
│ 👤 用户2             [踢出]  │
├─────────────────────────────┤
│                             │
│ 危险操作                     │
├─────────────────────────────┤
│ ┌───────────────────────┐   │
│ │ 🚪 退出/解散房间       │   │ ← 红色按钮
│ └───────────────────────┘   │
└─────────────────────────────┘
```

### 设置项设计
```dart
// 设置组标题
class _SectionHeader extends StatelessWidget {
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: ext.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// 设置项
class _SettingRow extends StatelessWidget {
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: ext.border),
        ),
      ),
      child: ListTile(
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

// 开关设置项
_SettingRow(
  title: '点歌审批',
  subtitle: '开启后点歌需要房主批准',
  trailing: Switch(
    value: requireApproval,
    onChanged: (value) => _updateSetting('approval', value),
  ),
)

// 危险操作按钮
Container(
  margin: EdgeInsets.all(16),
  padding: EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: ext.error.withValues(alpha: 0.1),
    borderRadius: NoraRadii.medium,
    border: Border.all(color: ext.error.withValues(alpha: 0.3)),
  ),
  child: Column(
    children: [
      Icon(Icons.warning_amber, size: 32, color: ext.error),
      SizedBox(height: 12),
      Text(
        room.isOwner ? '解散房间' : '退出房间',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: ext.error,
        ),
      ),
      SizedBox(height: 8),
      Text(
        room.isOwner
          ? '解散后所有成员将被移除，房间将永久关闭'
          : '退出后可通过邀请链接重新加入',
        style: TextStyle(
          fontSize: 12,
          color: ext.textSecondary,
        ),
        textAlign: TextAlign.center,
      ),
      SizedBox(height: 16),
      NoraPrimaryButton(
        label: room.isOwner ? '解散房间' : '退出房间',
        icon: Icons.exit_to_app,
        fullWidth: true,
        onPressed: _confirmLeave,
      ),
    ],
  ),
)
```

---

## 视觉规范

### 色彩系统

#### 主题色
- **强调色**：`ext.accent` - 用于主要操作、当前播放项
- **次要强调色**：`ext.accentSecondary` - 用于渐变、装饰
- **成功色**：`ext.success` - 用于审批通过、成功状态
- **错误色**：`ext.error` - 用于拒绝、危险操作、错误状态

#### 背景色
- **主背景**：`ext.background`
- **卡片背景**：`ext.surface`
- **次要背景**：`ext.surfaceVariant`
- **强调背景**：`ext.accent.withValues(alpha: 0.1)`

#### 文字色
- **主文字**：`ext.textPrimary`
- **次要文字**：`ext.textSecondary`
- **禁用文字**：`ext.textSecondary.withValues(alpha: 0.5)`
- **反色文字**：`Colors.white` (用于渐变按钮)

#### 边框色
- **默认边框**：`ext.border`
- **强调边框**：`ext.accent.withValues(alpha: 0.3)`
- **错误边框**：`ext.error.withValues(alpha: 0.3)`

### 圆角规范
- **小圆角**：`NoraRadii.small` (4dp) - 用于小组件、标签
- **中圆角**：`NoraRadii.medium` (12dp) - 用于卡片、按钮
- **大圆角**：`NoraRadii.large` (16dp) - 用于主卡片、弹窗
- **圆形**：`BorderRadius.circular(999)` - 用于头像、图标按钮

### 间距规范
- **超小间距**：4dp - 用于紧密相关的元素
- **小间距**：8dp - 用于同组内的元素
- **中间距**：12dp - 用于卡片边距
- **标准间距**：16dp - 用于页面边距
- **大间距**：24dp - 用于分组间隔
- **超大间距**：32dp - 用于空状态内边距

### 字体规范
- **超大标题**：24sp, Bold - 用于邀请码
- **大标题**：20sp, Bold - 用于页面标题
- **标题**：18sp, Bold - 用于歌曲名（播放区）
- **中标题**：16sp, SemiBold - 用于设置组标题
- **正文**：14sp, SemiBold - 用于歌曲名（列表）
- **小正文**：13sp, Regular - 用于描述、提示
- **辅助文字**：12sp, Regular - 用于艺术家、点歌人
- **标签**：11sp, SemiBold - 用于状态标签
- **时间戳**：10sp, Regular - 用于时间显示

### 阴影规范
```dart
// 轻阴影 - 用于悬浮卡片
BoxShadow(
  color: Colors.black.withValues(alpha: 0.05),
  blurRadius: 4,
  offset: Offset(0, 2),
)

// 中阴影 - 用于主要按钮
BoxShadow(
  color: ext.accent.withValues(alpha: 0.3),
  blurRadius: 12,
  offset: Offset(0, 4),
)

// 重阴影 - 用于弹窗
BoxShadow(
  color: Colors.black.withValues(alpha: 0.15),
  blurRadius: 24,
  offset: Offset(0, 8),
)
```

### 动效规范

#### 进入动画
- **淡入**：200ms, `Curves.easeOut`
- **滑入**：250ms, `Curves.easeOutCubic`

#### 退出动画
- **淡出**：150ms, `Curves.easeIn`
- **滑出**：200ms, `Curves.easeInCubic`

#### 交互动画
- **按钮点击**：100ms, `Curves.easeInOut`
- **卡片展开**：300ms, `Curves.easeInOutCubic`

#### 状态变化
- **颜色过渡**：200ms, `Curves.easeInOut`
- **尺寸变化**：250ms, `Curves.easeOutCubic`

### 交互规范

#### 可点击区域
- **最小点击区域**：44x44dp (遵循 Material Design)
- **列表项高度**：64dp (标准), 72dp (带副标题)
- **按钮高度**：48dp (标准), 40dp (紧凑)

#### 反馈
- **涟漪效果**：所有可点击元素使用 `InkWell` 或 `Material`
- **禁用状态**：透明度降至 0.5
- **加载状态**：显示 `CircularProgressIndicator`

#### 手势
- **点击**：单次操作（播放、点歌、发送）
- **长按**：次要操作（删除、编辑）
- **滑动**：列表滚动、标签页切换
- **拖拽**：队列排序（未来可选功能）

---

## 技术实现建议

### 状态管理
- 使用 `Riverpod` 管理房间状态
- 使用 `StreamProvider` 监听实时数据
- 使用 `FutureProvider` 处理异步操作

### 性能优化
- 使用 `ListView.builder` 构建长列表
- 使用 `AutomaticKeepAliveClientMixin` 保持标签页状态
- 使用 `RepaintBoundary` 隔离重绘区域
- 使用 `CachedNetworkImage` 缓存封面图片

### 错误处理
- 网络错误：显示重试按钮
- 权限错误：显示说明文案
- 操作失败：使用 `SnackBar` 提示

### 无障碍
- 所有图标按钮添加 `tooltip`
- 所有图片添加 `semanticLabel`
- 使用 `Semantics` 标注重要信息
- 确保对比度符合 WCAG AA 标准

---

## 未来扩展

### 第一阶段（当前）
- ✅ 基础房间功能
- ✅ 队列管理
- ✅ 点歌审批
- ✅ 聊天功能

### 第二阶段
- [ ] 房间主题自定义
- [ ] 表情包支持
- [ ] 语音聊天
- [ ] 歌词同步显示

### 第三阶段
- [ ] 房间历史记录
- [ ] 点歌统计
- [ ] 成员等级系统
- [ ] 房间排行榜

---

**设计版本**：v1.0  
**最后更新**：2024-12  
**维护者**：NoraMusic 设计团队
