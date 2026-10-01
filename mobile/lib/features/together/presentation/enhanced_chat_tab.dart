import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';
import 'package:noramusic/features/together/application/room_hub.dart';

/// 房间聊天标签页
///
/// 消息以服务端快照（LiveRoom.messages）为准：发送成功后由房间回执
/// 合并进快照并广播，所有成员可见。当前服务端仅支持文字消息。
class EnhancedChatTab extends ConsumerStatefulWidget {
  const EnhancedChatTab({
    super.key,
    required this.roomId,
    required this.enabled,
    required this.onSendMessage,
  });

  final String roomId;
  final bool enabled;
  final Function(String type, Map<String, dynamic> payload) onSendMessage;

  @override
  ConsumerState<EnhancedChatTab> createState() => _EnhancedChatTabState();
}

class _EnhancedChatTabState extends ConsumerState<EnhancedChatTab> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  bool _emojiOpen = false;
  bool _sending = false;
  int _seenCount = -1;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending || !widget.enabled) return;
    HapticFeedback.lightImpact();
    setState(() => _sending = true);
    try {
      await widget.onSendMessage('room.chat.send', {
        'messageId': DateTime.now().microsecondsSinceEpoch.toString(),
        'text': text,
      });
      _input.clear();
      if (_emojiOpen) setState(() => _emojiOpen = false);
    } catch (_) {
      // 发送失败由房间页的错误条统一提示。
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollBottom({required bool animate}) {
    if (!_scroll.hasClients) return;
    if (animate) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final room = ref.watch(roomHubProvider).room(widget.roomId);
    final messages = room?.messages ?? const <RoomMessage>[];

    if (messages.length != _seenCount) {
      final animate = _seenCount >= 0;
      _seenCount = messages.length;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _scrollBottom(animate: animate),
      );
    }

    return Column(
      children: [
        Expanded(
          child: messages.isEmpty
              ? const _ChatEmptyState()
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, index) =>
                      _ChatBubble(message: messages[index]),
                ),
        ),
        _buildComposer(tokens),
        if (_emojiOpen) _buildEmojiPanel(tokens),
      ],
    );
  }

  Widget _buildComposer(NoraThemeTokens tokens) {
    final hasText = _input.text.trim().isNotEmpty;
    final canSend = hasText && widget.enabled && !_sending;
    final barColor = Color.alphaBlend(tokens.colors.surface, tokens.colors.surface);

    return Opacity(
      opacity: widget.enabled ? 1 : 0.6,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: barColor,
          border: Border(top: BorderSide(color: tokens.colors.hairline)),
        ),
        child: SafeArea(
          top: false,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // 表情开关
              _CircleButton(
                tooltip: _emojiOpen ? '收起表情' : '表情',
                onTap: widget.enabled
                    ? () {
                        setState(() => _emojiOpen = !_emojiOpen);
                        if (_emojiOpen) {
                          _focus.unfocus();
                        } else {
                          _focus.requestFocus();
                        }
                      }
                    : null,
                child: Icon(
                  _emojiOpen
                      ? Icons.keyboard_rounded
                      : Icons.emoji_emotions_outlined,
                  size: 19,
                  color: tokens.colors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),

              // 输入框
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: tokens.colors.surfaceVariant.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.colors.hairline),
                  ),
                  alignment: Alignment.centerLeft,
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    enabled: widget.enabled,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    textInputAction: TextInputAction.send,
                    cursorColor: tokens.colors.accent,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: tokens.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: '说点什么…',
                      hintStyle: TextStyle(
                        fontSize: 13.5,
                        color: tokens.colors.textSecondary,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      counterText: '',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onTap: () {
                      if (_emojiOpen) setState(() => _emojiOpen = false);
                    },
                    onSubmitted: (_) => _send(),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 发送按钮
              _CircleButton(
                tooltip: '发送',
                gradient: canSend
                    ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
                    : null,
                color: canSend ? null : tokens.colors.surfaceVariant,
                onTap: canSend ? _send : null,
                child: _sending
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        Icons.send_rounded,
                        size: 17,
                        color: canSend ? Colors.white : tokens.colors.textSecondary,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmojiPanel(NoraThemeTokens tokens) {
    return Container(
      height: 264,
      decoration: BoxDecoration(
        color: Color.alphaBlend(tokens.colors.surface, tokens.colors.surface),
        border: Border(top: BorderSide(color: tokens.colors.hairline)),
      ),
      child: GridView.builder(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: _emojis.length,
        itemBuilder: (context, index) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _insertEmoji(_emojis[index]),
          child: Center(
            child: Text(_emojis[index], style: const TextStyle(fontSize: 22)),
          ),
        ),
      ),
    );
  }

  void _insertEmoji(String emoji) {
    final text = _input.text;
    final selection = _input.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    _input.text = text.replaceRange(start, end, emoji);
    _input.selection = TextSelection.collapsed(offset: start + emoji.length);
  }
}

/// 圆形按钮：默认浅色描边底，可切换为渐变底。
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.child,
    required this.tooltip,
    this.onTap,
    this.color,
    this.gradient,
  });

  final Widget child;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? color;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Material(
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Ink(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: gradient == null ? (color ?? tokens.colors.surface) : null,
            gradient: gradient,
            border: gradient == null ? Border.all(color: tokens.colors.hairline) : null,
          ),
          child: Tooltip(message: tooltip, child: Center(child: child)),
        ),
      ),
    );
  }
}

/// 单条聊天消息气泡
class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final RoomMessage message;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;

    if (message.system) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: tokens.colors.surfaceVariant.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            message.text,
            style: TextStyle(fontSize: 11, color: tokens.colors.textSecondary),
          ),
        ),
      );
    }

    final isMe = message.fromMe;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        gradient: isMe
            ? LinearGradient(colors: [tokens.colors.accent, tokens.colors.accent])
            : null,
        color: isMe
            ? null
            : Color.alphaBlend(tokens.colors.surface, tokens.colors.surface),
        border: isMe ? null : Border.all(color: tokens.colors.hairline),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(isMe ? 16 : 4),
          topRight: Radius.circular(isMe ? 4 : 16),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        ),
      ),
      child: Text(
        message.text,
        style: TextStyle(
          fontSize: 13.5,
          height: 1.5,
          color: isMe ? Colors.white : tokens.colors.textPrimary,
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            _ChatAvatar(name: message.author),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 2, bottom: 4),
                    child: Text(
                      message.author,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  ),
                bubble,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 聊天头像：按昵称哈希取成员调色板颜色，与成员条一致。
class _ChatAvatar extends StatelessWidget {
  const _ChatAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final color = memberPalette[name.hashCode.abs() % memberPalette.length];
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        name.characters.firstOrNull ?? '?',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// 聊天空状态
class _ChatEmptyState extends StatelessWidget {
  const _ChatEmptyState();

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tokens.colors.accent.withValues(alpha: 0.1),
            ),
            child: Icon(Icons.forum_outlined, size: 28, color: tokens.colors.accent),
          ),
          const SizedBox(height: 14),
          Text(
            '还没有消息',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: tokens.colors.textPrimary.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '说点什么，和房间里的人打个招呼',
            style: TextStyle(fontSize: 12, color: tokens.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

const _emojis = [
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
