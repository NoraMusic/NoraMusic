import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noramusic/features/agent/application/agent_orchestrator.dart';
import 'package:noramusic/features/agent/application/agent_settings.dart';
import 'package:noramusic/features/agent/application/speech_recognizer.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class AgentOverlayHost extends ConsumerStatefulWidget {
  const AgentOverlayHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AgentOverlayHost> createState() => _AgentOverlayHostState();
}

class _AgentOverlayHostState extends ConsumerState<AgentOverlayHost> {
  bool _open = false;
  bool _dragging = false;
  bool _initializedPosition = false;
  Size? _lastSize;
  double _left = 0;
  double _top = 220;

  double _min(double a, double b) => math.min(a, b).toDouble();

  double _max(double a, double b) => math.max(a, b).toDouble();

  double _panelHeight(Size size) {
    final padding = MediaQuery.paddingOf(context);
    final bottom = math.max(
      padding.bottom,
      MediaQuery.viewInsetsOf(context).bottom,
    ).toDouble();
    final available = size.height - padding.top - bottom - 72;
    return _min(640, _max(260, available));
  }

  double _bottomInset() {
    final padding = MediaQuery.paddingOf(context);
    final bottom = math.max(
      padding.bottom,
      MediaQuery.viewInsetsOf(context).bottom,
    ).toDouble();
    return bottom + 12 + 72;
  }

  void _initializePosition(Size size, AgentSettingsState settings) {
    if (_initializedPosition && _lastSize == size) return;
    final panelWidth = _min(380, _max(240, size.width - 24));
    final panelHeight = _panelHeight(size);
    _left = settings.settings.anchorX * _max(0, size.width - panelWidth);
    _top = settings.settings.anchorY * _max(0, size.height - panelHeight);
    _lastSize = size;
    _initializedPosition = true;
  }

  void _move(Offset delta, Size size) {
    final width = _open ? _min(380, _max(240, size.width - 24)) : 52.0;
    final height = _open ? _panelHeight(size) : 52.0;
    final topInset = MediaQuery.paddingOf(context).top + 12;
    final bottomInset = _bottomInset();
    setState(() {
      _dragging = true;
      _left = (_left + delta.dx).clamp(0.0, _max(0, size.width - width)).toDouble();
      _top = (_top + delta.dy).clamp(
        topInset,
        _max(topInset, size.height - bottomInset - height),
      ).toDouble();
    });
  }

  void _savePosition(Size size) {
    final height = _open ? _panelHeight(size) : 52.0;
    final y = (size.height <= height ? 0.34 : _top / (size.height - height)).toDouble();
    setState(() => _left = 0);
    unawaited(ref.read(agentSettingsProvider.notifier).setPanelAnchor(0, y));
  }

  void _close() {
    unawaited(ref.read(speechRecognizerProvider).stop().catchError((_) {}));
    ref.read(agentSessionProvider.notifier).clear();
    setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(agentSettingsProvider);
    final size = MediaQuery.sizeOf(context);
    _initializePosition(size, settings);
    if (!settings.settings.enabled) {
      if (_open) {
        _open = false;
        ref.read(agentSessionProvider.notifier).clear();
      }
      return widget.child;
    }

    final panelWidth = _min(380, _max(240, size.width - 24));
    final panelHeight = _panelHeight(size);
    final topInset = MediaQuery.paddingOf(context).top + 12;
    final bottomInset = _bottomInset();
    _left = _left
        .clamp(0.0, _max(0, size.width - (_open ? panelWidth : 52)))
        .toDouble();
    _top = _top
        .clamp(topInset, _max(topInset, size.height - bottomInset - (_open ? panelHeight : 52)))
        .toDouble();

    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        AnimatedPositioned(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          left: _left,
          top: _top,
          width: _open ? panelWidth : 52,
          height: _open ? panelHeight : 52,
          child: _open
              ? _AgentPanel(
                  onClose: _close,
                  onDrag: (delta) => _move(delta, size),
                  onDragEnd: () {
                    setState(() => _dragging = false);
                    _savePosition(size);
                  },
                )
              : _AgentLauncher(
                  configured: settings.ready,
                  dragging: _dragging,
                  onTap: () {
                    if (!settings.ready) {
                      context.push('/settings/agent');
                    } else {
                      setState(() => _open = true);
                    }
                  },
                  onDrag: (delta) => _move(delta, size),
                  onDragEnd: () {
                    setState(() => _dragging = false);
                    _savePosition(size);
                  },
                ),
        ),
      ],
    );
  }
}

class _AgentLauncher extends StatelessWidget {
  const _AgentLauncher({
    required this.configured,
    required this.dragging,
    required this.onTap,
    required this.onDrag,
    required this.onDragEnd,
  });

  final bool configured;
  final bool dragging;
  final VoidCallback onTap;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Semantics(
      button: true,
      label: configured ? '打开 Agent 音乐助手' : '配置 Agent 音乐助手',
      child: GestureDetector(
        onTap: onTap,
        onPanUpdate: (details) => onDrag(details.delta),
        onPanEnd: (_) => onDragEnd(),
        child: AnimatedScale(
          scale: dragging ? 0.94 : 1,
          duration: const Duration(milliseconds: 160),
          child: Material(
            color: tokens.colors.accent,
            elevation: 8,
            shadowColor: tokens.colors.shadow,
            borderRadius: BorderRadius.horizontal(
              right: Radius.circular(tokens.shape.lg),
            ),
            child: const Center(
              child: Icon(Icons.auto_awesome, color: Colors.white, size: 24),
            ),
          ),
        ),
      ),
    );
  }
}

class _AgentPanel extends StatelessWidget {
  const _AgentPanel({
    required this.onClose,
    required this.onDrag,
    required this.onDragEnd,
  });

  final VoidCallback onClose;
  final ValueChanged<Offset> onDrag;
  final VoidCallback onDragEnd;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Material(
      color: tokens.colors.surface,
      elevation: 14,
      shadowColor: tokens.colors.shadow,
      borderRadius: BorderRadius.circular(tokens.shape.lg),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (details) => onDrag(details.delta),
              onPanEnd: (_) => onDragEnd(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 20, color: tokens.colors.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Nora Agent',
                        style: TextStyle(
                          color: tokens.colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭并清空会话',
                      onPressed: onClose,
                      icon: Icon(Icons.close, color: tokens.colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
            const Expanded(child: _AgentConversation()),
            const _AgentComposer(),
          ],
        ),
      ),
    );
  }
}

class _AgentConversation extends ConsumerWidget {
  const _AgentConversation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(agentSessionProvider);
    final tokens = NoraTokens.of(context);
    if (session.messages.isEmpty && session.error == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            '告诉我你想听什么\n例如：播放周杰伦的晴天',
            textAlign: TextAlign.center,
            style: TextStyle(color: tokens.colors.textSecondary, height: 1.5),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      itemCount: session.messages.length + (session.error == null ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == session.messages.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(session.error!, style: TextStyle(color: tokens.colors.danger, fontSize: 12)),
          );
        }
        return _MessageBubble(message: session.messages[index]);
      },
    );
  }
}

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({required this.message});

  final AgentMessage message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = NoraTokens.of(context);
    final user = message.role == AgentMessageRole.user;
    final tool = message.role == AgentMessageRole.tool;
    final color = user ? tokens.colors.accent : tokens.colors.surfaceVariant;
    return Align(
      alignment: user ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: tool ? Border.all(color: tokens.colors.hairline) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tool && message.toolName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '已执行 ${message.toolName}',
                  style: TextStyle(color: tokens.colors.accent, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            Text(
              message.content,
              style: TextStyle(
                color: user ? Colors.white : tokens.colors.textPrimary,
                height: 1.4,
              ),
            ),
            for (final candidate in message.candidates)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => ref.read(agentSessionProvider.notifier).chooseTrack(candidate.reference),
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: tokens.colors.canvas.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.music_note, size: 18, color: tokens.colors.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${candidate.track.title}\n${candidate.track.artists.map((artist) => artist.name).join(' / ')}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: tokens.colors.textPrimary, fontSize: 12),
                          ),
                        ),
                        Icon(Icons.chevron_right, size: 18, color: tokens.colors.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AgentComposer extends ConsumerStatefulWidget {
  const _AgentComposer();

  @override
  ConsumerState<_AgentComposer> createState() => _AgentComposerState();
}

class _AgentComposerState extends ConsumerState<_AgentComposer> {
  late final TextEditingController _controller;
  StreamSubscription<SpeechEvent>? _speechSubscription;
  bool _listening = false;
  String? _speechError;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _speechSubscription = ref.read(speechRecognizerProvider).events.listen((event) {
      if (!mounted) return;
      if (event.text.isNotEmpty) {
        _controller
          ..text = event.text
          ..selection = TextSelection.collapsed(offset: event.text.length);
      }
      setState(() {
        _speechError = event.error;
        if (event.isFinal || event.error != null) _listening = false;
      });
    });
  }

  @override
  void dispose() {
    _speechSubscription?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggleSpeech() async {
    final recognizer = ref.read(speechRecognizerProvider);
    if (_listening) {
      await recognizer.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    try {
      setState(() {
        _speechError = null;
        _listening = true;
      });
      await recognizer.start();
    } catch (_) {
      if (mounted) {
        setState(() {
          _listening = false;
          _speechError = '无法使用语音识别，请检查麦克风权限';
        });
      }
    }
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    ref.read(agentSessionProvider.notifier).send(text);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(agentSessionProvider);
    final tokens = NoraTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Column(
        children: [
          if (_speechError != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(_speechError!, style: TextStyle(color: tokens.colors.danger, fontSize: 11)),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: _listening ? '正在聆听…' : '输入音乐指令',
                    filled: true,
                    fillColor: tokens.colors.surfaceVariant,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: _listening ? '停止语音识别' : '开始语音识别',
                onPressed: session.running ? null : _toggleSpeech,
                icon: Icon(_listening ? Icons.stop_circle_outlined : Icons.mic_none_outlined),
                color: _listening ? tokens.colors.danger : tokens.colors.accent,
              ),
              IconButton(
                tooltip: session.running ? '停止 Agent' : '发送',
                onPressed: session.running
                    ? () => ref.read(agentSessionProvider.notifier).cancel()
                    : _send,
                icon: Icon(session.running ? Icons.stop : Icons.send),
                color: tokens.colors.accent,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
