import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/domain/models/track.dart';
import 'package:noramusic/features/agent/application/agent_orchestrator.dart';
import 'package:noramusic/features/agent/application/agent_speech_service.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/features/agent/presentation/agent_empty_state.dart';
import 'package:noramusic/features/agent/presentation/agent_input_bar.dart';
import 'package:noramusic/features/agent/presentation/agent_message_bubble.dart';
import 'package:noramusic/features/agent/presentation/agent_music_card_list.dart';
import 'package:noramusic/features/player/presentation/player_notifier.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Nora Agent 统一全屏对话页面
///
/// 布局结构：品牌化头部 → 消息流（用户渐变气泡右 / Nora 扁平回复左）→ 吸底胶囊输入栏
/// 状态保持：使用 AutomaticKeepAliveClientMixin
class AgentAssistantPage extends ConsumerStatefulWidget {
  const AgentAssistantPage({super.key});

  @override
  ConsumerState<AgentAssistantPage> createState() => _AgentAssistantPageState();
}

class _AgentAssistantPageState extends ConsumerState<AgentAssistantPage>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();
  bool _userScrolledAway = false;
  bool _isRecording = false;
  bool _voiceActionInFlight = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final distanceFromBottom = position.maxScrollExtent - position.pixels;

    // 用户主动滚动到距离底部超过 200px 时，标记为"已离开底部"
    if (distanceFromBottom > 200) {
      _userScrolledAway = true;
    } else if (distanceFromBottom < 20) {
      // 用户滚回底部附近时，恢复自动滚动
      _userScrolledAway = false;
    }
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    ref.read(agentSessionProvider.notifier).send(text);
    _inputController.clear();

    // 发送后自动滚动到底部
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _playTrack(Track track) {
    // 直接播放，不经过 LLM
    ref.read(playerProvider.notifier).playCatalogTrack(track);

    // 本地添加一条工具消息
    ref
        .read(agentSessionProvider.notifier)
        .addToolMessage('已播放《${track.title}》', 'play_song');
  }

  void _playAllTracks(List<Track> tracks) {
    if (tracks.isEmpty) return;

    // 替换队列并播放第一首
    ref.read(playerProvider.notifier).playLibraryQueue(tracks);

    // 本地添加一条工具消息
    ref
        .read(agentSessionProvider.notifier)
        .addToolMessage('已播放全部 ${tracks.length} 首歌曲', 'play_playlist');
  }

  Future<void> _startVoiceRecording() async {
    if (_isRecording || _voiceActionInFlight) return;
    setState(() {
      _isRecording = true;
      _voiceActionInFlight = true;
    });
    try {
      final speech = ref.read(agentSpeechServiceProvider);
      await speech.startRecording();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isRecording = false;
          _voiceActionInFlight = false;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('录音失败：$e')));
      }
      return;
    }
    if (mounted) setState(() => _voiceActionInFlight = false);
  }

  Future<void> _stopVoiceRecording() async {
    if (!_isRecording || _voiceActionInFlight) return;
    setState(() {
      _isRecording = false;
      _voiceActionInFlight = true;
    });
    try {
      final speech = ref.read(agentSpeechServiceProvider);
      final text = await speech.stopAndTranscribe();
      if (text.isNotEmpty) {
        _send(text);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('语音识别失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _voiceActionInFlight = false);
    }
  }

  void _scheduleScrollToBottom() {
    if (_userScrolledAway) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      _scrollController.jumpTo(position.maxScrollExtent);
    });
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空对话'),
        content: const Text('确定要清空当前对话记录吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      ref.read(agentSessionProvider.notifier).clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // 必须调用以支持 AutomaticKeepAliveClientMixin
    final session = ref.watch(agentSessionProvider);
    final speech = ref.watch(agentSpeechServiceProvider);
    final tokens = NoraTokens.of(context);

    // 自动滚动到底部
    if (session.messages.isNotEmpty) {
      _scheduleScrollToBottom();
    }

    final viewInsets = MediaQuery.viewInsetsOf(context);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final keyboardOpen = viewInsets.bottom > 0;
    // 输入栏底部预留：迷你播放器高度 + 间距；键盘弹出时改为贴键盘
    final inputBottom = keyboardOpen
        ? viewInsets.bottom + 12.0
        : tokens.heights.miniPlayer + 16.0 + safeBottom;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: tokens.colors.canvas,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            const NoraAvatar(size: 30),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nora Agent',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.colors.textPrimary,
                  ),
                ),
                Text(
                  '你的 AI 音乐助手',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: tokens.colors.textTertiary,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: '清空对话',
            onPressed: _confirmClear,
          ),
        ],
      ),
      body: Stack(
        children: [
          // 顶部环境光渐变
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 240,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      tokens.colors.accent.withValues(alpha: 0.05),
                      tokens.colors.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 消息流
          Positioned.fill(
            child: session.messages.isEmpty && session.error == null
                ? AgentEmptyState(onQuickAction: _send)
                : ListView.builder(
                    controller: _scrollController,
                    // 底部为吸底输入栏 + 迷你播放器预留空间
                    // Reserve the progress panel above the composer so the
                    // last message remains visible while ASR is in flight.
                    padding: EdgeInsets.fromLTRB(0, 4, 0, 132 + inputBottom),
                    itemCount:
                        session.messages.length +
                        (session.error != null ? 1 : 0) +
                        (session.running ? 1 : 0),
                    itemBuilder: (context, index) {
                      // 错误消息
                      if (session.error != null &&
                          index == session.messages.length) {
                        return _buildError(session.error!, tokens);
                      }

                      // Loading 指示器
                      if (session.running && index == session.messages.length) {
                        return _buildTypingIndicator(tokens);
                      }

                      final message = session.messages[index];
                      final isStreaming =
                          session.running &&
                          index == session.messages.length - 1 &&
                          message.role == AgentMessageRole.assistant;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AgentMessageBubble(
                            message: message,
                            isStreaming: isStreaming,
                          ),
                          if (message.candidates.isNotEmpty)
                            AgentMusicCardList(
                              tracks: message.candidates
                                  .map((c) => c.track)
                                  .toList(),
                              onPlay: _playTrack,
                              onPlayAll: _playAllTracks,
                            ),
                        ],
                      );
                    },
                  ),
          ),
          // 吸底输入栏 + 上方渐变过渡带
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<AgentSpeechProgress>(
                  valueListenable: speech.progress,
                  builder: (context, progress, _) {
                    if (!progress.active) return const SizedBox.shrink();
                    return _SpeechProgressPanel(
                      progress: progress,
                      tokens: tokens,
                    );
                  },
                ),
                IgnorePointer(
                  child: Container(
                    height: 24,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tokens.colors.canvas.withValues(alpha: 0),
                          tokens.colors.canvas,
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  color: tokens.colors.canvas,
                  padding: EdgeInsets.only(bottom: inputBottom),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: AgentInputBar(
                      controller: _inputController,
                      onSend: _send,
                      onVoiceStart: _startVoiceRecording,
                      onVoiceStop: _stopVoiceRecording,
                      enabled: !session.running && !_voiceActionInFlight,
                      isRecording: _isRecording,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(String error, NoraTokens tokens) {
    return Container(
      margin: const EdgeInsets.only(top: 12, left: 16, right: 16),
      decoration: BoxDecoration(
        color: tokens.colors.dangerSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: tokens.colors.danger,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 16,
                      color: tokens.colors.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        error,
                        style: TextStyle(
                          color: tokens.colors.danger,
                          fontSize: 12.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(NoraTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, top: 16),
      child: Row(
        children: [
          const NoraAvatar(size: 26),
          const SizedBox(width: 10),
          _TypingDot(delay: 0, tokens: tokens),
          const SizedBox(width: 5),
          _TypingDot(delay: 150, tokens: tokens),
          const SizedBox(width: 5),
          _TypingDot(delay: 300, tokens: tokens),
        ],
      ),
    );
  }
}

class _SpeechProgressPanel extends StatelessWidget {
  const _SpeechProgressPanel({required this.progress, required this.tokens});

  final AgentSpeechProgress progress;
  final NoraTokens tokens;

  @override
  Widget build(BuildContext context) {
    final fraction = progress.progress;
    final percentage = fraction == null
        ? null
        : '${(fraction * 100).round().clamp(0, 100)}%';
    final elapsedSeconds = progress.elapsed.inSeconds;
    final elapsed = elapsedSeconds < 60
        ? '${elapsedSeconds}s'
        : '${elapsedSeconds ~/ 60}m ${elapsedSeconds % 60}s';

    return Semantics(
      label: '语音识别：${progress.label}',
      value: percentage == null ? '已用时 $elapsed' : '已完成 $percentage',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.colors.hairline),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      progress.phase == AgentSpeechPhase.recording
                          ? Icons.mic_outlined
                          : Icons.graphic_eq_outlined,
                      size: 16,
                      color: tokens.colors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        progress.label,
                        style: TextStyle(
                          color: tokens.colors.textPrimary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      percentage ?? elapsed,
                      style: TextStyle(
                        color: tokens.colors.textSecondary,
                        fontSize: 11.5,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: fraction,
                    minHeight: 3,
                    backgroundColor: tokens.colors.surfaceVariant,
                    valueColor: AlwaysStoppedAnimation(tokens.colors.accent),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypingDot extends StatefulWidget {
  const _TypingDot({required this.delay, required this.tokens});

  final int delay;
  final NoraTokens tokens;

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );
    _opacity = Tween<double>(begin: 0.35, end: 1.0).animate(curved);
    _scale = Tween<double>(begin: 0.7, end: 1.0).animate(curved);
    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _controller.repeat(reverse: true);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: widget.tokens.colors.accent,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
