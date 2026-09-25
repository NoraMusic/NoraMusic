import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

class EmptyState extends StatelessWidget {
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

  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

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

class ErrorState extends StatelessWidget {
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

  final String title;
  final String description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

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

class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label = '加载中', this.height = 160});

  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: NoraSpacing.s16),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _StateContent extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(NoraSpacing.s24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 36, color: colors.textSecondary),
                const SizedBox(height: NoraSpacing.s16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.titleMedium?.copyWith(color: colors.textPrimary),
                ),
                const SizedBox(height: NoraSpacing.s8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: colors.textSecondary),
                ),
                if (onAction != null) ...[
                  const SizedBox(height: NoraSpacing.s20),
                  FilledButton(onPressed: onAction, child: Text(actionLabel!)),
                ],
                if (onSecondaryAction != null) ...[
                  const SizedBox(height: NoraSpacing.s8),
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
