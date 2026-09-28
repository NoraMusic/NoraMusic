import 'package:flutter/material.dart';
import 'package:noramusic/designsystem/nora_theme.dart';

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
    final colors = NoraThemeExtension.of(context);
    final text = Theme.of(context).textTheme;
    final unavailable = unavailableReason != null;
    return InkWell(
      onTap: unavailable ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: NoraSpacing.s16,
          vertical: NoraSpacing.s12,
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
                          ? colors.textSecondary
                          : colors.textPrimary,
                    ),
                  ),
                  if (description != null)
                    Text(
                      description!,
                      style: text.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  if (unavailable)
                    Text(
                      unavailableReason!,
                      style: text.bodySmall?.copyWith(color: colors.warning),
                    ),
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: NoraSpacing.s8),
              Flexible(
                child: Text(
                  value!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: text.bodySmall?.copyWith(color: colors.textSecondary),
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
