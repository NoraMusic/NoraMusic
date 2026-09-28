import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/features/together/application/audio_service.dart';

/// 语音录制界面
class VoiceRecordingOverlay extends StatefulWidget {
  const VoiceRecordingOverlay({
    super.key,
    required this.onCancel,
    required this.onSend,
  });

  final VoidCallback onCancel;
  final Function(int durationSeconds) onSend;

  @override
  State<VoiceRecordingOverlay> createState() => _VoiceRecordingOverlayState();
}

class _VoiceRecordingOverlayState extends State<VoiceRecordingOverlay> {
  Duration _duration = Duration.zero;
  Timer? _timer;
  bool _isCancelling = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() {
        _duration = Duration(seconds: timer.tick);
      });
    });
  }

  void updateCancelState(bool isCancelling) {
    if (_isCancelling != isCancelling) {
      setState(() => _isCancelling = isCancelling);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    return Container(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(32),
          margin: const EdgeInsets.symmetric(horizontal: 32),
          decoration: BoxDecoration(
            color: ext.surface,
            borderRadius: NoraRadii.large,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, 8),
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
                  PulseAnimation(
                    color: _isCancelling ? ext.error : ext.accent,
                  ),

                  // 麦克风图标
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isCancelling ? ext.error : ext.accent,
                    ),
                    child: const Icon(
                      Icons.mic,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // 时长显示
              Text(
                _formatDuration(_duration),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                  color: ext.textPrimary,
                ),
              ),

              const SizedBox(height: 16),

              // 提示文字
              Text(
                _isCancelling ? '松开取消发送' : '松开发送，上滑取消',
                style: TextStyle(
                  fontSize: 13,
                  color: _isCancelling ? ext.error : ext.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}

/// 脉冲动画组件
class PulseAnimation extends StatefulWidget {
  const PulseAnimation({super.key, required this.color});
  final Color color;

  @override
  State<PulseAnimation> createState() => _PulseAnimationState();
}

class _PulseAnimationState extends State<PulseAnimation>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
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

/// 表情包选择器
class EmojiStickerPicker extends StatefulWidget {
  const EmojiStickerPicker({
    super.key,
    required this.onEmojiSelected,
    required this.onStickerSelected,
  });

  final Function(String emoji) onEmojiSelected;
  final Function(String stickerUrl) onStickerSelected;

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
        border: Border(
          top: BorderSide(color: ext.border),
        ),
      ),
      child: Column(
        children: [
          // 标签栏
          TabBar(
            controller: _tabController,
            labelColor: ext.accent,
            unselectedLabelColor: ext.textSecondary,
            indicatorColor: ext.accent,
            tabs: const [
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
                EmojiGrid(onSelected: widget.onEmojiSelected),
                StickerGrid(onSelected: widget.onStickerSelected),
                const FavoriteGrid(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Emoji 网格
class EmojiGrid extends StatelessWidget {
  EmojiGrid({super.key, required this.onSelected});

  final Function(String) onSelected;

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
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 8,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: _commonEmojis.length,
      itemBuilder: (context, index) {
        final emoji = _commonEmojis[index];
        return InkWell(
          onTap: () => onSelected(emoji),
          borderRadius: BorderRadius.circular(8),
          child: Center(
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 28),
            ),
          ),
        );
      },
    );
  }
}

/// 表情包网格
class StickerGrid extends StatelessWidget {
  const StickerGrid({super.key, required this.onSelected});

  final Function(String) onSelected;

  @override
  Widget build(BuildContext context) {
    final ext = NoraThemeExtension.of(context);

    // 示例表情包数据
    final stickers = List.generate(20, (i) => 'sticker_$i');

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: stickers.length,
      itemBuilder: (context, index) {
        return GestureDetector(
          onTap: () {
            // TODO: 发送表情包
            onSelected(stickers[index]);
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

/// 收藏表情包网格
class FavoriteGrid extends StatelessWidget {
  const FavoriteGrid({super.key});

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
          const SizedBox(height: 16),
          Text(
            '暂无收藏的表情',
            style: TextStyle(
              fontSize: 14,
              color: ext.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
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

/// 增强的聊天输入栏（支持文字、语音、表情包）
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.onSendText,
    required this.onSendVoice,
    required this.onSendSticker,
    this.enabled = true,
  });

  final Function(String) onSendText;
  final Function(String voiceUrl, int durationSeconds) onSendVoice;
  final Function(String) onSendSticker;
  final bool enabled;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _controller = TextEditingController();
  bool _isRecording = false;
  bool _showEmojiPicker = false;
  DateTime? _recordStartTime;
  Offset? _initialTouchPosition;
  OverlayEntry? _recordingOverlay;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _recordingOverlay?.remove();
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
            onEmojiSelected: (emoji) {
              _controller.text += emoji;
            },
            onStickerSelected: (stickerUrl) {
              widget.onSendSticker(stickerUrl);
              setState(() => _showEmojiPicker = false);
            },
          ),

        // 输入栏
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: BoxDecoration(
            color: ext.surface,
            border: Border(top: BorderSide(color: ext.border)),
          ),
          child: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // 表情包按钮
                IconButton(
                  icon: Icon(
                    _showEmojiPicker
                        ? Icons.keyboard
                        : Icons.emoji_emotions_outlined,
                  ),
                  tooltip: _showEmojiPicker ? '键盘' : '表情',
                  onPressed: widget.enabled
                      ? () {
                          setState(() => _showEmojiPicker = !_showEmojiPicker);
                          if (!_showEmojiPicker) {
                            FocusScope.of(context).unfocus();
                          }
                        }
                      : null,
                ),

                const SizedBox(width: 8),

                // 输入框（始终显示）
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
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
                      style: const TextStyle(fontSize: 14),
                      decoration: const InputDecoration(
                        hintText: '说点什么…',
                        border: InputBorder.none,
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(
                          vertical: 8,
                        ),
                      ),
                      onTap: () {
                        // 点击输入框时关闭表情选择器
                        if (_showEmojiPicker) {
                          setState(() => _showEmojiPicker = false);
                        }
                      },
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // 语音按钮（当没有文字时显示）
                if (!hasText)
                  GestureDetector(
                    onLongPressStart: _startRecording,
                    onLongPressMoveUpdate: _updateRecording,
                    onLongPressEnd: (_) => _stopRecording(false),
                    onLongPressCancel: () => _stopRecording(true),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _isRecording
                            ? ext.accent.withValues(alpha: 0.15)
                            : ext.surfaceVariant,
                        border: Border.all(
                          color: _isRecording ? ext.accent : ext.border,
                        ),
                      ),
                      child: Icon(
                        Icons.mic,
                        color: _isRecording
                            ? ext.accent
                            : ext.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),

                const SizedBox(width: 8),

                // 发送按钮
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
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
                    icon: const Icon(Icons.send, size: 20),
                    color: hasText ? Colors.white : ext.textSecondary,
                    tooltip: '发送',
                    onPressed: hasText && widget.enabled
                        ? _sendTextMessage
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _startRecording(LongPressStartDetails details) async {
    if (!widget.enabled) return;

    // 导入音频服务
    final audioService = AudioService();

    // 检查权限
    final hasPermission = await audioService.checkMicrophonePermission();
    if (!hasPermission) {
      final granted = await audioService.requestMicrophonePermission();
      if (!granted) {
        _showToast('需要麦克风权限才能录音');
        return;
      }
    }

    setState(() {
      _isRecording = true;
      _recordStartTime = DateTime.now();
      _initialTouchPosition = details.globalPosition;
    });

    // 显示录音界面
    _recordingOverlay = OverlayEntry(
      builder: (context) => VoiceRecordingOverlay(
        onCancel: () => _stopRecording(true),
        onSend: (duration) => _stopRecording(false),
      ),
    );
    Overlay.of(context).insert(_recordingOverlay!);

    // 开始录音
    try {
      await audioService.startRecording();
    } catch (e) {
      _showToast('录音失败：${e.toString()}');
      _stopRecording(true);
    }
  }

  void _updateRecording(LongPressMoveUpdateDetails details) {
    if (_initialTouchPosition == null || _recordingOverlay == null) return;

    final dy = details.globalPosition.dy - _initialTouchPosition!.dy;
    // 向上滑动超过 80dp 视为取消
    final isCancelling = dy < -80;

    // 更新录音界面状态
    final overlayState = _recordingOverlay!.mounted
        ? context.findAncestorStateOfType<_VoiceRecordingOverlayState>()
        : null;
    overlayState?.updateCancelState(isCancelling);
  }

  void _stopRecording(bool cancelled) async {
    if (!_isRecording || _recordStartTime == null) return;

    final duration = DateTime.now().difference(_recordStartTime!);
    setState(() {
      _isRecording = false;
      _recordStartTime = null;
      _initialTouchPosition = null;
    });

    // 移除录音界面
    _recordingOverlay?.remove();
    _recordingOverlay = null;

    final audioService = AudioService();

    // 录音时长小于1秒视为无效
    if (duration.inSeconds < 1) {
      await audioService.cancelRecording();
      _showToast('录音时间太短');
      return;
    }

    if (cancelled) {
      // 取消录音
      await audioService.cancelRecording();
      return;
    }

    // 停止录音并获取结果
    try {
      final result = await audioService.stopRecording();
      if (result == null) {
        _showToast('录音失败');
        return;
      }

      // 上传录音文件
      _showToast('正在上传语音...');
      final voiceUrl = await audioService.uploadVoiceFile(result.filePath);

      // 发送语音消息
      widget.onSendVoice(voiceUrl, result.duration.inSeconds);
    } catch (e) {
      _showToast('发送语音失败：${e.toString()}');
    }
  }

  void _sendTextMessage() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    widget.onSendText(text);
    _controller.clear();
  }

  void _showToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 1),
      ),
    );
  }
}
