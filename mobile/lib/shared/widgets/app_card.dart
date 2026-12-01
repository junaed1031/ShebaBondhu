import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';

/// Standard rounded card container with optional tap handler and title header.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final String? title;
  final IconData? icon;
  final Color? iconColor;
  final Widget? trailing;
  final Color? backgroundColor;
  final Color? borderColor;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.margin,
    this.onTap,
    this.title,
    this.icon,
    this.iconColor,
    this.trailing,
    this.backgroundColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final resolvedIconColor = iconColor ?? colorScheme.primary;

    final Widget body = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: resolvedIconColor.withValues(alpha: 0.12),
                      borderRadius: AppRadius.chipBorder,
                    ),
                    child: Icon(icon, size: 22, color: resolvedIconColor),
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  trailing!,
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          child,
        ],
      ),
    );

    final ShapeBorder? customShape = borderColor != null
        ? RoundedRectangleBorder(
            borderRadius: AppRadius.cardBorder,
            side: BorderSide(color: borderColor!),
          )
        : null;

    return Card(
      color: backgroundColor,
      margin: margin,
      shape: customShape,
      child: onTap != null
          ? InkWell(
              onTap: onTap,
              borderRadius: AppRadius.cardBorder,
              child: body,
            )
          : body,
    );
  }
}
