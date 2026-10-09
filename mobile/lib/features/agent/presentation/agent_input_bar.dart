import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 输入栏 - 吸底胶囊输入框 + 语音（点击开始/再次点击停止）/发送按钮
class AgentInputBar extends StatefulWidget {
  const AgentInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.onVoiceStart,
    this.onVoiceStop,
    this.enabled = true,
    this.isRecording = false,
  });

  final TextEditingController controller;
  final void Function(String) onSend;

  /// 点击语音按钮开始收音
  final VoidCallback? onVoiceStart;

  /// 再次点击语音按钮停止收音并识别
  final VoidCallback? onVoiceStop;

  final bool enabled;
  final bool isRecording;

  @override
  State<AgentInputBar> createState() => _AgentInputBarState();
}

class _AgentInputBarState extends State<AgentInputBar> {
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.trim().isNotEmpty;
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = widget.controller.text.trim().isNotEmpty;
    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
    }
  }

  void _submit() {
    final text = widget.controller.text.trim();
    if (text.isNotEmpty) {
      widget.onSend(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final canSend = widget.enabled && _hasText;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 5, 6, 5),
      decoration: BoxDecoration(
        color: tokens.colors.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: tokens.colors.hairline, width: 1),
        boxShadow: [
          BoxShadow(
            color: tokens.colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Icon(
              Icons.auto_awesome,
              size: 16,
              color: tokens.colors.accent.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              enabled: widget.enabled,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: widget.enabled ? (_) => _submit() : null,
              decoration: InputDecoration(
                hintText: widget.isRecording ? '正在聆听，松开发送…' : '告诉我你想听什么…',
                hintStyle: TextStyle(
                  color: widget.isRecording
                      ? tokens.colors.danger
                      : tokens.colors.textTertiary,
                  fontSize: 14,
                ),
                // 覆盖全局 InputDecorationTheme 的灰色填充，
                // 输入区域与外层胶囊融为一体
                filled: false,
                border: InputBorder.none,
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              style: TextStyle(color: tokens.colors.textPrimary, fontSize: 14),
            ),
          ),
          const SizedBox(width: 8),
          if (widget.onVoiceStart != null)
            _VoiceToggleButton(
              recording: widget.isRecording,
              enabled: widget.enabled,
              onStart: widget.onVoiceStart!,
              onStop: widget.onVoiceStop ?? () {},
            ),
          _SendButton(enabled: canSend, onTap: _submit),
        ],
      ),
    );
  }
}

/// 发送按钮 - 实心圆形，无文本时禁用
class _SendButton extends StatelessWidget {
  const _SendButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 36,
        height: 36,
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled ? tokens.colors.accent : tokens.colors.surfaceVariant,
        ),
        child: Icon(
          Icons.arrow_upward_rounded,
          size: 20,
          color: enabled
              ? tokens.colors.textOnAccent
              : tokens.colors.textTertiary,
        ),
      ),
    );
  }
}

/// 语音按钮 - 点击开始、再次点击停止；录音中实心红色并呼吸脉冲
class _VoiceToggleButton extends StatefulWidget {
  const _VoiceToggleButton({
    required this.recording,
    required this.enabled,
    required this.onStart,
    required this.onStop,
  });

  final bool recording;
  final bool enabled;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  State<_VoiceToggleButton> createState() => _VoiceToggleButtonState();
}

class _VoiceToggleButtonState extends State<_VoiceToggleButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.recording) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _VoiceToggleButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recording && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!widget.recording && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final recording = widget.recording;

    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 36,
      height: 36,
      margin: const EdgeInsets.only(bottom: 4, right: 4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: recording ? tokens.colors.danger : Colors.transparent,
        border: recording
            ? null
            : Border.all(color: tokens.colors.hairlineStrong, width: 1),
      ),
      child: Icon(
        recording ? Icons.mic : Icons.mic_none_outlined,
        size: 19,
        color: recording
            ? tokens.colors.textOnAccent
            : tokens.colors.textSecondary,
      ),
    );

    final label = recording ? '停止录音' : '开始录音';
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: widget.enabled
              ? (recording ? widget.onStop : widget.onStart)
              : null,
          child: recording
              ? ScaleTransition(
                  scale: Tween<double>(begin: 1.0, end: 1.12).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                  ),
                  child: button,
                )
              : button,
        ),
      ),
    );
  }
}
