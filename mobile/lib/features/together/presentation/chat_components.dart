import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';

/// 聊天消息类型
enum ChatMessageType {
  text,
  voice,
  sticker,
}

/// 聊天消息数据模型
class ChatMessage {
  final String id;
  final String senderName;
  final ChatMessageType type;
  final String content; // 文字内容、语音URL、表情包URL
  final DateTime timestamp;
  final int? durationSeconds; // 语音时长

  const ChatMessage({
    required this.id,
    required this.senderName,
    required this.type,
    required this.content,
    required this.timestamp,
    this.durationSeconds,
  });

  bool get isMe => senderName == '我';
}

/// 用户头像组件
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.name,
    this.size = 32,
  });

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: _generateGradient(name),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  List<Color> _generateGradient(String text) {
    final hash = text.hashCode.abs();
    final hue = (hash % 360).toDouble();
    return [
      HSLColor.fromAHSL(1, hue, 0.7, 0.5).toColor(),
      HSLColor.fromAHSL(1, (hue + 30) % 360, 0.7, 0.6).toColor(),
    ];
  }
}

/// 文字消息气泡
class TextChatBubble extends StatelessWidget {
  const TextChatBubble({
    super.key,
    required this.message,
  });

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isMe = message.isMe;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            ChatAvatar(name: message.senderName, size: 32),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // 发送者名称
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 4),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isMe ? ext.accent : ext.surfaceVariant,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(isMe ? 16 : 4),
                      topRight: Radius.circular(isMe ? 4 : 16),
                      bottomLeft: const Radius.circular(16),
                      bottomRight: const Radius.circular(16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    message.content,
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
            const SizedBox(width: 8),
            ChatAvatar(name: message.senderName, size: 32),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

/// 语音消息气泡
class VoiceChatBubble extends StatefulWidget {
  const VoiceChatBubble({
    super.key,
    required this.message,
    required this.onPlay,
  });

  final ChatMessage message;
  final VoidCallback onPlay;

  @override
  State<VoiceChatBubble> createState() => _VoiceChatBubbleState();
}

class _VoiceChatBubbleState extends State<VoiceChatBubble> {
  bool _isPlaying = false;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isMe = widget.message.isMe;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            ChatAvatar(name: widget.message.senderName, size: 32),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 4),
                    child: Text(
                      widget.message.senderName,
                      style: TextStyle(
                        fontSize: 11,
                        color: ext.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),

                // 语音气泡
                GestureDetector(
                  onTap: () {
                    setState(() => _isPlaying = !_isPlaying);
                    widget.onPlay();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isMe ? ext.accent : ext.surfaceVariant,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(isMe ? 16 : 4),
                        topRight: Radius.circular(isMe ? 4 : 16),
                        bottomLeft: const Radius.circular(16),
                        bottomRight: const Radius.circular(16),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 播放按钮
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isMe
                                ? Colors.white.withValues(alpha: 0.2)
                                : ext.accent.withValues(alpha: 0.15),
                          ),
                          child: Icon(
                            _isPlaying ? Icons.pause : Icons.play_arrow,
                            color: isMe ? Colors.white : ext.accent,
                            size: 20,
                          ),
                        ),

                        const SizedBox(width: 12),

                        // 波形或时长
                        if (_isPlaying)
                          VoiceWaveform(
                            color: isMe ? Colors.white : ext.accent,
                            width: 80,
                          )
                        else
                          Row(
                            children: [
                              Icon(
                                Icons.graphic_eq,
                                size: 16,
                                color: isMe
                                    ? Colors.white.withValues(alpha: 0.8)
                                    : ext.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${widget.message.durationSeconds ?? 0}"',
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
                    _formatTime(widget.message.timestamp),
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
            const SizedBox(width: 8),
            ChatAvatar(name: widget.message.senderName, size: 32),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

/// 语音波形动画组件
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.color,
    required this.width,
  });

  final Color color;
  final double width;

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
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

/// 表情包消息气泡
class StickerChatBubble extends StatelessWidget {
  const StickerChatBubble({
    super.key,
    required this.message,
    required this.onLongPress,
  });

  final ChatMessage message;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    final isMe = message.isMe;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isMe) ...[
            ChatAvatar(name: message.senderName, size: 32),
            const SizedBox(width: 8),
          ],
          Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 4),
                  child: Text(
                    message.senderName,
                    style: TextStyle(
                      fontSize: 11,
                      color: ext.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),

              // 表情包图片
              GestureDetector(
                onLongPress: onLongPress,
                child: Container(
                  constraints:
                      const BoxConstraints(maxWidth: 200, maxHeight: 200),
                  child: ClipRRect(
                    borderRadius: NoraRadii.medium,
                    child: Image.network(
                      message.content,
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Container(
                          width: 120,
                          height: 120,
                          color: ext.surfaceVariant,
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
                            color: ext.surfaceVariant,
                            borderRadius: NoraRadii.medium,
                          ),
                          child: Icon(
                            Icons.broken_image,
                            size: 48,
                            color: ext.textSecondary,
                          ),
                        );
                      },
                    ),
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
          if (isMe) ...[
            const SizedBox(width: 8),
            ChatAvatar(name: message.senderName, size: 32),
          ],
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
}

/// 聊天空状态
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({super.key});

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 64,
              color: ext.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              '暂无消息',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: ext.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '发送第一条消息开始聊天',
              style: TextStyle(
                fontSize: 13,
                color: ext.textSecondary.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
