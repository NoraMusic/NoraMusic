import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_buttons.dart';
import 'package:noramusic/designsystem/skeleton/nora_skeleton.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

/// 空状态占位：图标 + 标题 + 描述 + 可选主/次操作。
class EmptyState extends StatelessWidget {
  /// 创建空状态。
  const EmptyState({
    super.key,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  }) : assert((actionLabel == null) == (onAction == null)),
       assert((secondaryActionLabel == null) == (onSecondaryAction == null));

  /// 标题文案。
  final String title;
  /// 说明文案。
  final String description;
  /// 主操作按钮文案，与 onAction 成对出现。
  final String? actionLabel;
  /// 主操作回调。
  final VoidCallback? onAction;
  /// 次操作按钮文案，与 onSecondaryAction 成对出现。
  final String? secondaryActionLabel;
  /// 次操作回调。
  final VoidCallback? onSecondaryAction;

  /// 复用统一状态内容布局，图标为音乐库。
  @override
  Widget build(BuildContext context) => _StateContent(
    icon: Icons.library_music_outlined,
    title: title,
    description: description,
    actionLabel: actionLabel,
    onAction: onAction,
    secondaryActionLabel: secondaryActionLabel,
    onSecondaryAction: onSecondaryAction,
  );
}

/// 错误状态占位：图标 + 标题 + 描述 + 可选重试/次操作。
class ErrorState extends StatelessWidget {
  /// 创建错误状态。
  const ErrorState({
    super.key,
    required this.title,
    required this.description,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  }) : assert((actionLabel == null) == (onAction == null)),
       assert((secondaryActionLabel == null) == (onSecondaryAction == null));

  /// 标题文案。
  final String title;
  /// 错误说明文案。
  final String description;
  /// 主操作按钮文案，与 onAction 成对出现。
  final String? actionLabel;
  /// 主操作回调（如重试）。
  final VoidCallback? onAction;
  /// 次操作按钮文案，与 onSecondaryAction 成对出现。
  final String? secondaryActionLabel;
  /// 次操作回调。
  final VoidCallback? onSecondaryAction;

  /// 复用统一状态内容布局，图标为错误提示。
  @override
  Widget build(BuildContext context) => _StateContent(
    icon: Icons.error_outline,
    title: title,
    description: description,
    actionLabel: actionLabel,
    onAction: onAction,
    secondaryActionLabel: secondaryActionLabel,
    onSecondaryAction: onSecondaryAction,
  );
}

/// 通用内容加载占位，支持传入与正文匹配的骨架布局。
class LoadingState extends StatelessWidget {
  /// 创建加载占位。
  const LoadingState({
    super.key,
    this.label = '加载中',
    this.height = 160,
    this.skeleton,
  });

  /// 提示文案。
  final String label;

  /// 占位区域高度。
  final double height;

  /// 可选的内容占位。
  final Widget? skeleton;

  @override
  Widget build(BuildContext context) {
    final tokens = NoraThemeTokens.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: NoraSkeletonGroup(
        label: label,
        child: Center(
          child:
              skeleton ??
              NoraSkeletonBox(
                width: tokens.heights.rowComfortable * 2,
                height: tokens.space.md,
                borderRadius: tokens.shape.rPill,
              ),
        ),
      ),
    );
  }
}

/// 空/错误状态共用的图标 + 文案 + 操作布局。
class _StateContent extends StatelessWidget {
  /// 创建状态内容。
  const _StateContent({
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onAction,
    required this.secondaryActionLabel,
    required this.onSecondaryAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  /// 渲染居中的图标、标题、描述与可选主/次操作按钮。
  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: EdgeInsets.all(tokens.space.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 36, color: tokens.colors.textSecondary),
                SizedBox(height: tokens.space.md),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.titleMedium?.copyWith(color: tokens.colors.textPrimary),
                ),
                SizedBox(height: tokens.space.xs),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: tokens.colors.textSecondary),
                ),
                if (onAction != null) ...[
                  SizedBox(height: tokens.space.lg),
                  NoraPrimaryButton(label: actionLabel!, onPressed: onAction),
                ],
                if (onSecondaryAction != null) ...[
                  SizedBox(height: tokens.space.xs),
                  TextButton(
                    onPressed: onSecondaryAction,
                    child: Text(secondaryActionLabel!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
