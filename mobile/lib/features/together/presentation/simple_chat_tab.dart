import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

/// 简化的聊天标签页 - 基于原型设计
class SimpleChatTab extends StatefulWidget {
  const SimpleChatTab({
    super.key,
    required this.enabled,
    required this.onSendMessage,
  });

  final bool enabled;
  final Function(String text) onSendMessage;

  @override
  State<SimpleChatTab> createState() => _SimpleChatTabState();
}

class _SimpleChatTabState extends State<SimpleChatTab> {
  final _chatController = TextEditingController();
  bool _emojiOpen = false;

  @override
  void dispose() {
    _chatController.dispose();
    super.dispose();
  }

  void _send() {
    final text = _chatController.text.trim();
    if (text.isEmpty) return;

    widget.onSendMessage(text);
    _chatController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Column(
      children: [
        // 消息列表占位
        const Expanded(
          child: Center(
            child: Text(
              '消息列表待实现',
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),

        // 输入栏
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              // 表情按钮
              _chatButton(
                Icon(
                  Icons.emoji_emotions_outlined,
                  size: 18,
                  color: ext.textSecondary,
                ),
                () => setState(() => _emojiOpen = !_emojiOpen),
              ),
              const SizedBox(width: 8),

              // @ 提醒按钮
              _chatButton(
                Text(
                  '@',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: ext.textSecondary,
                  ),
                ),
                () {
                  // TODO: 实现 @ 成员功能
                },
              ),
              const SizedBox(width: 8),

              // 输入框
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: ext.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: ext.border),
                  ),
                  child: TextField(
                    controller: _chatController,
                    enabled: widget.enabled,
                    style: const TextStyle(fontSize: 13.5),
                    cursorColor: ext.accent,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: '说点什么…',
                      hintStyle: TextStyle(
                        fontSize: 13.5,
                        color: ext.textSecondary,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 发送按钮
              GestureDetector(
                onTap: widget.enabled ? _send : null,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: widget.enabled
                        ? LinearGradient(colors: ext.sourceActionGradient)
                        : null,
                    color: widget.enabled ? null : ext.surfaceVariant,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.send,
                    size: 17,
                    color: widget.enabled ? Colors.white : ext.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),

        // 表情面板
        if (_emojiOpen)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ext.surface,
              borderRadius: NoraRadii.medium,
              border: Border.all(color: ext.border),
            ),
            child: GridView.count(
              crossAxisCount: 8,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (final emoji in _emojis)
                  GestureDetector(
                    onTap: () {
                      _chatController.text += emoji;
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(
                        emoji,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 21),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _chatButton(Widget child, VoidCallback onTap) {
    final ext = NoraThemeExtension.of(context);
    return GestureDetector(
      onTap: widget.enabled ? onTap : null,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: ext.surface,
          shape: BoxShape.circle,
          border: Border.all(color: ext.border),
        ),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

const _emojis = [
  '😀', '😃', '😄', '😁', '😆', '😅', '🤣', '😂',
  '🙂', '🙃', '😉', '😊', '😇', '🥰', '😍', '🤩',
  '😘', '😗', '😚', '😙', '🥲', '😋', '😛', '😜',
  '🤪', '😝', '🤑', '🤗', '🤭', '🤫', '🤔', '🤐',
  '🤨', '😐', '😑', '😶', '😏', '😒', '🙄', '😬',
  '🤥', '😌', '😔', '😪', '🤤', '😴', '😷', '🤒',
  '🤕', '🤢', '🤮', '🤧', '🥵', '🥶', '🥴', '😵',
  '🤯', '🤠', '🥳', '🥸', '😎', '🤓', '🧐', '😕',
];
