import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';

/// Semantic visual variants for [StatusChip].
enum StatusChipVariant {
  success,
  warning,
  danger,
  info,
  neutral,
}

/// Compact pill chip backed by semantic [AppColors] tokens.
class StatusChip extends StatelessWidget {
  final String label;
  final StatusChipVariant variant;
  final IconData? icon;

  const StatusChip({
    super.key,
    required this.label,
    this.variant = StatusChipVariant.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);

    final (Color bg, Color fg, Color border) = switch (variant) {
      StatusChipVariant.success => (
          appColors.successContainer,
          appColors.onSuccessContainer,
          appColors.success.withValues(alpha: 0.35),
        ),
      StatusChipVariant.warning => (
          appColors.warningContainer,
          appColors.onWarningContainer,
          appColors.warning.withValues(alpha: 0.35),
        ),
      StatusChipVariant.danger => (
          appColors.dangerContainer,
          appColors.onDangerContainer,
          appColors.danger.withValues(alpha: 0.35),
        ),
      StatusChipVariant.info => (
          appColors.infoContainer,
          appColors.onInfoContainer,
          appColors.info.withValues(alpha: 0.35),
        ),
      StatusChipVariant.neutral => (
          colorScheme.surfaceContainerHighest,
          colorScheme.onSurfaceVariant,
          colorScheme.outlineVariant,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.chipBorder,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
