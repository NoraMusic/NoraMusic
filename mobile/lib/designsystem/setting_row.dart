import 'package:flutter/material.dart';
import 'package:noramusic/theme/tokens/theme_tokens.dart';

class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.title,
    this.description,
    this.value,
    this.unavailableReason,
    this.onTap,
  });

  final String title;
  final String? description;
  final String? value;
  final String? unavailableReason;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<NoraThemeTokens>()!;
    final text = Theme.of(context).textTheme;
    final unavailable = unavailableReason != null;
    return InkWell(
      onTap: unavailable ? null : onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space.md,
          vertical: tokens.space.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: text.bodyLarge?.copyWith(
                      color: unavailable
                          ? tokens.colors.textSecondary
                          : tokens.colors.textPrimary,
                    ),
                  ),
                  if (description != null)
                    Text(
                      description!,
                      style: text.bodySmall?.copyWith(
                        color: tokens.colors.textSecondary,
                      ),
                    ),
                  if (unavailable)
                    Text(
                      unavailableReason!,
                      style: text.bodySmall?.copyWith(color: tokens.colors.warning),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              SizedBox(width: tokens.space.xs),
              Flexible(
                child: Text(
                  value!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: text.bodySmall?.copyWith(color: tokens.colors.textSecondary),
                ),
              ),
            ],
            if (onTap != null && !unavailable)
              const Icon(Icons.chevron_right, size: 20),
          ],
        ),
      ),
    );
  }
}
