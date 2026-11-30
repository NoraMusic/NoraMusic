import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noramusic/core/platform/app_platform.dart';
import 'package:noramusic/designsystem/glass/nora_glass_app_bar.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/routing/route_pages.dart' show routeBack;
import 'package:noramusic/designsystem/glass/glass_card.dart';
import 'package:noramusic/designsystem/nora_sheet.dart';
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
  /// 创建 Nora Agent 全屏对话页面。
  const AgentAssistantPage({super.key});

  /// 创建助手页状态。
  @override
  ConsumerState<AgentAssistantPage> createState() => _AgentAssistantPageState();
}

/// 助手页状态：管理消息流滚动、文本/语音输入、直接播歌快捷操作与录音进度展示。
class _AgentAssistantPageState extends ConsumerState<AgentAssistantPage>
    with AutomaticKeepAliveClientMixin {
  final _scrollController = ScrollController();
  final _inputController = TextEditingController();
  bool _userScrolledAway = false;
  bool _isRecording = false;
  bool _voiceActionInFlight = false;

  /// 保持页面存活，切走再回来时保留对话记录与滚动位置。
  @override
  bool get wantKeepAlive => true;

  /// 监听滚动位置以判断用户是否离开了底部。
  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  /// 释放滚动与输入控制器。
  @override
  void dispose() {
    _scrollController.dispose();
    _inputController.dispose();
    super.dispose();
  }

  /// 根据距底部的距离更新"用户是否已离开底部"标记，控制新消息是否自动滚动。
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

  /// 提交用户文本给 Agent 会话，清空输入框并滚动到底部。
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

  /// 直接播放候选卡片中的单曲（绕过 LLM），并在会话里补一条本地工具消息。
  void _playTrack(Track track) {
    // 直接播放，不经过 LLM
    ref.read(playerProvider.notifier).playCatalogTrack(track);

    // 本地添加一条工具消息
    ref
        .read(agentSessionProvider.notifier)
        .addToolMessage('已播放《${track.title}》', 'play_song');
  }

  /// 用候选列表替换播放队列并从第一首开始播放，同时补一条本地工具消息。
  void _playAllTracks(List<Track> tracks) {
    if (tracks.isEmpty) return;

    // 替换队列并播放第一首
    ref.read(playerProvider.notifier).playLibraryQueue(tracks);

    // 本地添加一条工具消息
    ref
        .read(agentSessionProvider.notifier)
        .addToolMessage('已播放全部 ${tracks.length} 首歌曲', 'play_playlist');
  }

  /// 开始语音录音；录音中或有语音操作在途时忽略，失败时回滚状态并提示。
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

  /// 停止录音并做语音转写，识别出的文本非空时直接作为用户消息发送。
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

  /// 在新消息渲染后跳到底部；用户已手动离开底部时不打断阅读。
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
      builder: (context) => NoraGlassDialog(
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

  /// 渲染头部、消息流与吸底输入栏；流式回复期间展示打字指示器。
  @override
  Widget build(BuildContext context) {
    super.build(context); // 必须调用以支持 AutomaticKeepAliveClientMixin
    final session = ref.watch(agentSessionProvider);
    final speech = isIOS ? null : ref.watch(agentSpeechServiceProvider);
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
      body: ImmersiveGlassAppBar(
        toolbarHeight: NoraGlassToolbar.heightOf(context, hasSubtitle: true),
        header: NoraGlassToolbar(
          title: 'Nora Agent',
          subtitle: '你的 AI 音乐助手',
          titleLeading: const NoraAvatar(size: 30),
          centerTitle: false,
          onBack: () => routeBack(context, '/discover'),
          trailing: NoraGlassIconButton(
            icon: Icons.delete_sweep_outlined,
            tooltip: '清空对话',
            minTapSize: kMinInteractiveDimension,
            onTap: _confirmClear,
          ),
        ),
        bodyBuilder: (topPadding) => Stack(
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
                  ? AgentEmptyState(
                      topPadding: topPadding,
                      onQuickAction: _send,
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      // 底部为吸底输入栏 + 迷你播放器预留空间
                      // 同时在输入栏上方为语音识别进度面板留出位置，
                      // 保证 ASR 进行中时最后一条消息仍然可见。
                      padding: EdgeInsets.fromLTRB(
                        0,
                        topPadding,
                        0,
                        132 + inputBottom,
                      ),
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

                        // 加载指示器（AI 正在回复）
                        if (session.running &&
                            index == session.messages.length) {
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
                  if (speech != null) ValueListenableBuilder<AgentSpeechProgress>(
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
                        onVoiceStart: isIOS ? null : _startVoiceRecording,
                        onVoiceStop: isIOS ? null : _stopVoiceRecording,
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
      ),
    );
  }

  /// 构建会话错误提示条（左侧危险色竖条 + 图标 + 错误文本）。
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

  /// 构建"Nora 正在输入"的三点跳动指示器。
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

/// 语音识别进度面板：在输入栏上方展示录音/转写阶段、标签与百分比或已用时长。
class _SpeechProgressPanel extends StatelessWidget {
  /// 创建进度面板，[progress] 为语音服务进度快照，[tokens] 提供主题色。
  const _SpeechProgressPanel({required this.progress, required this.tokens});

  /// 当前语音识别进度快照。
  final AgentSpeechProgress progress;
  /// 用于取色的主题 token。
  final NoraTokens tokens;

  /// 渲染进度卡片，并提供无障碍朗读标签。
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
        child: GlassCard(
          intensity: GlassIntensity.light,
          borderRadius: BorderRadius.circular(14),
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
    );
  }
}

/// 打字指示器的单个圆点，通过透明度与缩放循环动画表现"正在输入"。
class _TypingDot extends StatefulWidget {
  /// 创建圆点，[delay] 为启动延迟（毫秒），用于三点错开跳动。
  const _TypingDot({required this.delay, required this.tokens});

  /// 动画启动延迟，制造依次跳动的错峰效果。
  final int delay;
  /// 用于取色的主题 token。
  final NoraTokens tokens;

  /// 创建圆点动画状态。
  @override
  State<_TypingDot> createState() => _TypingDotState();
}

/// 圆点动画状态：延迟 [delay] 毫秒后开始往返播放透明度与缩放动画。
class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  /// 初始化往返动画，并按配置的延迟错峰启动。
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

  /// 销毁动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 渲染随动画跳动的强调色圆点。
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
