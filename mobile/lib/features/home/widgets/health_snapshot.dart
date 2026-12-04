import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/metric_tile.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class HealthSnapshotCard extends ConsumerWidget {
  const HealthSnapshotCard({super.key});

  void _openReadings(BuildContext context) {
    try {
      context.push('/readings');
    } catch (_) {}
  }

  void _openAddReading(BuildContext context) {
    try {
      context.push('/readings/add');
    } catch (_) {}
  }

  Color? _statusColorForReading(ReadingModel? reading, AppColors appColors) {
    if (reading == null) return null;
    switch (reading.severity.trim().toLowerCase()) {
      case 'red':
        return appColors.danger;
      case 'yellow':
        return appColors.warning;
      case 'green':
        return appColors.success;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);
    final locale = l10n.localeName;
    final snapshotAsync = ref.watch(healthSnapshotProvider);

    return Column(
      key: const Key('health_snapshot_card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.healthSnapshotTitle,
          icon: Icons.monitor_heart_outlined,
          trailing: TextButton(
            key: const Key('health_snapshot_readings_button'),
            onPressed: () => _openReadings(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    l10n.readingsSectionLink,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        snapshotAsync.when(
          loading: () => AppCard(
            child: LoadingView(
              key: const Key('health_snapshot_loading'),
              message: l10n.healthSnapshotLoading,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            ),
          ),
          error: (err, stack) => AppCard(
            child: ErrorStateView(
              key: const Key('health_snapshot_error'),
              message: l10n.healthSnapshotError,
              retryButtonKey: const Key('health_snapshot_retry_button'),
              onRetry: () => ref.read(healthSnapshotProvider.notifier).refresh(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            ),
          ),
          data: (snapshot) {
            if (snapshot.isEmpty) {
              return AppCard(
                child: EmptyStateView(
                  key: const Key('health_snapshot_empty'),
                  icon: Icons.monitor_heart_outlined,
                  title: l10n.noReadingsYet,
                  message: l10n.healthSnapshotEmptyDesc,
                  actionLabel: l10n.addReading,
                  actionIcon: Icons.add_rounded,
                  actionButtonKey: const Key('health_snapshot_add_button'),
                  onAction: () => _openAddReading(context),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                ),
              );
            }

            final sugarReading = snapshot.latestSugar;
            final bpReading = snapshot.latestBp;

            return Column(
              key: const Key('health_snapshot_content'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildReadingTile(
                  context: context,
                  tileKey: const Key('snapshot_sugar_row'),
                  trendIconKey: const Key('sugar_trend_icon'),
                  icon: Icons.water_drop_outlined,
                  label: l10n.latestSugarLabel,
                  reading: sugarReading,
                  valueText: sugarReading != null
                      ? formatSugarValue(
                          sugarReading.value ?? 0,
                          sugarReading.unit,
                          locale: locale,
                        )
                      : '—',
                  unit: sugarReading?.unit,
                  trendDirection: snapshot.sugarTrend?.direction,
                  statusColor: _statusColorForReading(sugarReading, appColors),
                  locale: locale,
                  l10n: l10n,
                  theme: theme,
                  onTap: () => _openReadings(context),
                ),
                const SizedBox(height: AppSpacing.md),
                _buildReadingTile(
                  context: context,
                  tileKey: const Key('snapshot_bp_row'),
                  trendIconKey: const Key('bp_trend_icon'),
                  icon: Icons.favorite_outline_rounded,
                  label: l10n.latestBpLabel,
                  reading: bpReading,
                  valueText: bpReading != null
                      ? formatBpValue(
                          bpReading.systolic ?? 0,
                          bpReading.diastolic ?? 0,
                          locale: locale,
                        )
                      : '—',
                  unit: bpReading?.unit,
                  trendDirection: snapshot.bpTrend?.direction,
                  statusColor: _statusColorForReading(bpReading, appColors),
                  locale: locale,
                  l10n: l10n,
                  theme: theme,
                  onTap: () => _openReadings(context),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    key: const Key('health_snapshot_add_button'),
                    onPressed: () => _openAddReading(context),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 22),
                    label: Text(l10n.addReading),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildReadingTile({
    required BuildContext context,
    required Key tileKey,
    required Key trendIconKey,
    required IconData icon,
    required String label,
    required ReadingModel? reading,
    required String valueText,
    required String? unit,
    required String? trendDirection,
    required Color? statusColor,
    required String locale,
    required AppLocalizations l10n,
    required ThemeData theme,
    required VoidCallback onTap,
  }) {
    final timeStr = reading != null
        ? formatReadingDateTime(reading.measuredAt, locale: locale)
        : '';

    final String? subtitle;
    if (reading == null) {
      subtitle = l10n.noReadingsYet;
    } else if (timeStr.isNotEmpty) {
      subtitle = l10n.measuredAtLabel(timeStr);
    } else {
      subtitle = null;
    }

    return MetricTile(
      key: tileKey,
      label: label,
      value: valueText,
      unit: unit,
      icon: icon,
      statusColor: statusColor,
      subtitle: subtitle,
      trailing: reading != null && trendDirection != null
          ? _TrendBadge(
              key: trendIconKey,
              direction: trendDirection,
              l10n: l10n,
            )
          : null,
      onTap: onTap,
    );
  }
}

class _TrendBadge extends StatelessWidget {
  final String direction;
  final AppLocalizations l10n;

  const _TrendBadge({
    super.key,
    required this.direction,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final (IconData icon, String tooltip) = switch (direction) {
      'up' => (Icons.trending_up_rounded, l10n.trendUpTooltip),
      'down' => (Icons.trending_down_rounded, l10n.trendDownTooltip),
      _ => (Icons.trending_flat_rounded, l10n.trendStableTooltip),
    };

    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: AppRadius.chipBorder,
        ),
        child: Icon(
          icon,
          size: 20,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
