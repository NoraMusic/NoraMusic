import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// Agent 快捷操作 - 2 列纵向卡片网格，点击直接发送示例指令
///
/// 助手对话流程中位于空状态引导区下方，方便新用户一键发起常用指令。
class AgentQuickActionChips extends StatelessWidget {
  /// 创建快捷指令网格；[onSelect] 在点击某条指令时触发。
  const AgentQuickActionChips({
    super.key,
    required this.actions,
    required this.onSelect,
  });

  /// 快捷指令文本列表。
  final List<String> actions;
  /// 选中某条指令时的回调。
  final void Function(String) onSelect;

  /// 与示例指令按顺序对应的图标（循环使用）。
  static const _icons = [
    Icons.play_arrow_rounded,
    Icons.recommend_outlined,
    Icons.spa_outlined,
    Icons.history_rounded,
    Icons.pause_circle_outline_rounded,
    Icons.favorite_border_rounded,
  ];

  /// 渲染 2 列快捷指令卡片网格，随索引错峰入场。
  @override
  Widget build(BuildContext context) {
    final tokens = NoraTokens.of(context);
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 3.4,
      ),
      itemCount: actions.length,
      itemBuilder: (context, index) {
        final action = actions[index];
        return _StaggeredItem(
          index: index,
          child: InkWell(
            onTap: () => onSelect(action),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: tokens.colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.colors.hairline, width: 1),
              ),
              child: Row(
                children: [
                  Icon(
                    _icons[index % _icons.length],
                    size: 15,
                    color: tokens.colors.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      action,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 入场 stagger 动画 - 淡入 + 轻微上移
class _StaggeredItem extends StatefulWidget {
  /// 创建带入场动画的列表项；[index] 决定动画延迟。
  const _StaggeredItem({required this.index, required this.child});

  /// 列表项序号，用于计算错峰延迟。
  final int index;
  /// 被动画包装的子组件。
  final Widget child;

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

/// 驱动单个列表项淡入上移动画的状态。
class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _offset;

  /// 初始化动画，并按 index 延迟启动，形成逐项错峰入场效果。
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    final curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = curved;
    _offset = Tween<Offset>(
      begin: const Offset(0, 0.15),
      end: Offset.zero,
    ).animate(curved);
    Future.delayed(Duration(milliseconds: 150 + widget.index * 50), () {
      if (mounted) _controller.forward();
    });
  }

  /// 释放动画控制器。
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 用淡入 + 上移过渡包装子组件。
  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _offset, child: widget.child),
    );
  }
}
