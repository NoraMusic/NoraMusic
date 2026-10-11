import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_markdown_text.dart';
import 'package:noramusic/features/agent/domain/agent_models.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 消息气泡组件 - 支持用户消息、AI 回复和工具消息的统一渲染
///
/// 助手对话流程的主体：消息列表中的每条消息都经该组件按角色分发渲染。
class AgentMessageBubble extends StatefulWidget {
  /// 创建消息气泡；[isStreaming] 表示该条 AI 回复仍在流式输出。
  const AgentMessageBubble({
    super.key,
    required this.message,
    this.isStreaming = false,
  });

  /// 要渲染的对话消息。
  final AgentMessage message;
  /// 是否处于流式输出中（显示加载指示并禁用折叠）。
  final bool isStreaming;

  /// 创建维护折叠状态的气泡 State。
  @override
  State<AgentMessageBubble> createState() => _AgentMessageBubbleState();
}

/// 消息气泡状态：维护 AI 长回复的展开/收起。
class _AgentMessageBubbleState extends State<AgentMessageBubble> {
  /// AI 长回复是否已展开。
  bool _expanded = false;

  /// 仅对非流式且超过 120 字的 AI 回复做折叠。
  bool _shouldTruncate() {
    return widget.message.content.length > 120 &&
           !widget.isStreaming &&
           widget.message.role == AgentMessageRole.assistant;
  }

  /// 折叠状态下只显示前 120 字并追加省略号。
  String _displayText() {
    if (!_shouldTruncate() || _expanded) {
      return widget.message.content;
    }
    return '${widget.message.content.substring(0, 120)}...';
  }

  /// 按消息角色分发到工具条目、用户气泡或 AI 回复分支。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    final isUser = widget.message.role == AgentMessageRole.user;
    final isAssistant = widget.message.role == AgentMessageRole.assistant;
    final isTool = widget.message.role == AgentMessageRole.tool;

    if (isTool) return _buildToolMessage(tokens);
    if (isUser) return _buildUserBubble(context, tokens);
    if (isAssistant) return _buildAssistantMessage(tokens);
    return const SizedBox.shrink();
  }

  /// 工具消息：时间线风格的进度条目
  Widget _buildToolMessage(NoraTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 3, bottom: 3),
      child: Row(
        children: [
          Container(
            width: 2,
            height: 24,
            decoration: BoxDecoration(
              color: tokens.colors.accent.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(1),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: tokens.colors.surfaceVariant,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle,
                    size: 13,
                    color: tokens.colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      widget.message.content.length > 60
                          ? '${widget.message.content.substring(0, 60)}...'
                          : widget.message.content,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.colors.textSecondary,
                        fontSize: 11.5,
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
    );
  }

  /// 用户消息：右侧渐变气泡
  Widget _buildUserBubble(BuildContext context, NoraTokens tokens) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        margin: const EdgeInsets.only(left: 64, top: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tokens.colors.accent, tokens.colors.accentPress],
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(4),
          ),
          boxShadow: [
            BoxShadow(
              color: tokens.colors.accent.withValues(alpha: 0.22),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Text(
          widget.message.content,
          style: TextStyle(
            color: tokens.colors.textOnAccent,
            fontSize: 15,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  /// AI 回复：扁平排版 + Nora 头像标识
  Widget _buildAssistantMessage(NoraTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 24, top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const NoraAvatar(size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Nora',
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (widget.isStreaming) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tokens.colors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                NoraMarkdownText(
                  _displayText(),
                  style: TextStyle(
                    color: tokens.colors.textPrimary,
                    fontSize: 15,
                    height: 1.55,
                  ),
                ),
                if (_shouldTruncate())
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: GestureDetector(
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Text(
                        _expanded ? '收起' : '展开',
                        style: TextStyle(
                          color: tokens.colors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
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
}

/// Nora 品牌头像 - 渐变圆形 + sparkle 图标
class NoraAvatar extends StatelessWidget {
  /// 创建指定尺寸（默认 26）的 Nora 头像。
  const NoraAvatar({super.key, this.size = 26});

  /// 头像直径。
  final double size;

  /// 渲染渐变圆形背景与 sparkle 图标。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tokens.colors.accent, tokens.colors.accentPress],
        ),
      ),
      child: Icon(
        Icons.auto_awesome,
        size: size * 0.55,
        color: tokens.colors.textOnAccent,
      ),
    );
  }
}
