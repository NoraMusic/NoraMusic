import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/features/together/presentation/chat_components.dart';
import 'package:noramusic/features/together/presentation/chat_input.dart';
import 'package:noramusic/features/together/application/chat_state.dart';
import 'package:noramusic/features/together/application/audio_service.dart';

/// 增强的聊天标签页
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
  final AudioService _audioService = AudioService();
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// 发送文字消息
  Future<void> _sendTextMessage(String text) async {
    if (text.trim().isEmpty) return;

    // 添加到本地状态
    ref.read(chatMessagesProvider.notifier).addTextMessage(
          widget.roomId,
          '我',
          text,
        );

    // 发送到服务器
    await widget.onSendMessage('room.chat.send', {
      'messageId': DateTime.now().millisecondsSinceEpoch.toString(),
      'text': text,
    });

    // 滚动到底部
    _scrollToBottom();
  }

  /// 发送语音消息
  Future<void> _sendVoiceMessage(String voiceUrl, int durationSeconds) async {
    try {
      // 添加到本地状态
      ref.read(chatMessagesProvider.notifier).addVoiceMessage(
            widget.roomId,
            '我',
            voiceUrl,
            durationSeconds,
          );

      // 发送到服务器
      await widget.onSendMessage('room.chat.send', {
        'messageId': DateTime.now().millisecondsSinceEpoch.toString(),
        'type': 'voice',
        'voiceUrl': voiceUrl,
        'duration': durationSeconds,
      });

      // 滚动到底部
      _scrollToBottom();
    } catch (e) {
      _showError('发送语音失败：${e.toString()}');
    }
  }

  /// 发送表情包消息
  Future<void> _sendStickerMessage(String stickerUrl) async {
    // 添加到本地状态
    ref.read(chatMessagesProvider.notifier).addStickerMessage(
          widget.roomId,
          '我',
          stickerUrl,
        );

    // 发送到服务器
    await widget.onSendMessage('room.chat.send', {
      'messageId': DateTime.now().millisecondsSinceEpoch.toString(),
      'type': 'sticker',
      'stickerUrl': stickerUrl,
    });

    // 滚动到底部
    _scrollToBottom();
  }

  /// 播放语音消息
  void _playVoiceMessage(String messageId, String voiceUrl) async {
    try {
      final voiceState = ref.read(voicePlaybackProvider);

      if (voiceState.playingMessageId == messageId && voiceState.isPlaying) {
        // 暂停当前播放
        await _audioService.pauseVoice();
        ref.read(voicePlaybackProvider.notifier).pause();
      } else {
        // 播放新消息
        await _audioService.playVoice(voiceUrl);
        ref.read(voicePlaybackProvider.notifier).play(messageId);
      }
    } catch (e) {
      // 显示友好的错误提示
      if (e is UnimplementedError) {
        _showError('语音播放功能开发中，敬请期待');
      } else {
        _showError('播放失败：${e.toString()}');
      }
    }
  }

  /// 显示表情包操作菜单
  void _showStickerActions(String stickerUrl) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.star),
              title: const Text('收藏表情'),
              onTap: () {
                ref
                    .read(favoriteStickersProvider.notifier)
                    .add(stickerUrl);
                Navigator.pop(context);
                _showSuccess('已添加到收藏');
              },
            ),
            ListTile(
              leading: const Icon(Icons.download),
              title: const Text('保存到相册'),
              onTap: () async {
                Navigator.pop(context);
                try {
                  await StickerService().downloadSticker(stickerUrl);
                  _showSuccess('保存成功');
                } catch (e) {
                  _showError('保存失败：${e.toString()}');
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 滚动到底部
  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      Future.delayed(const Duration(milliseconds: 100), () {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      });
    }
  }

  /// 显示错误提示
  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  /// 显示成功提示
  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allMessages = ref.watch(chatMessagesProvider);
    final messages = allMessages[widget.roomId] ?? [];
    final voiceState = ref.watch(voicePlaybackProvider);

    return Column(
      children: [
        // 消息列表
        Expanded(
          child: messages.isEmpty
              ? const ChatEmptyState()
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];

                    switch (message.type) {
                      case ChatMessageType.text:
                        return TextChatBubble(message: message);

                      case ChatMessageType.voice:
                        return VoiceChatBubble(
                          message: message,
                          onPlay: () => _playVoiceMessage(
                            message.id,
                            message.content,
                          ),
                        );

                      case ChatMessageType.sticker:
                        return StickerChatBubble(
                          message: message,
                          onLongPress: () => _showStickerActions(
                            message.content,
                          ),
                        );
                    }
                  },
                ),
        ),

        // 输入栏
        ChatInputBar(
          enabled: widget.enabled,
          onSendText: _sendTextMessage,
          onSendVoice: (voiceUrl, duration) async {
            await _sendVoiceMessage(voiceUrl, duration);
          },
          onSendSticker: _sendStickerMessage,
        ),
      ],
    );
  }
}
