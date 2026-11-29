import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final snapshotAsync = ref.watch(healthSnapshotProvider);

    return Container(
      key: const Key('health_snapshot_card'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 24.0),
      padding: const EdgeInsets.all(20.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.monitor_heart_outlined,
                  color: theme.colorScheme.primary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n?.healthSnapshotTitle ?? 'Health Snapshot',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                  ),
                ),
              ),
              TextButton(
                key: const Key('health_snapshot_readings_button'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => _openReadings(context),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n?.readingsSectionLink ?? 'Readings',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Body
          snapshotAsync.when(
            loading: () => Container(
              key: const Key('health_snapshot_loading'),
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n?.healthSnapshotLoading ?? 'Loading readings...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            error: (err, stack) => Container(
              key: const Key('health_snapshot_error'),
              padding: const EdgeInsets.symmetric(vertical: 16),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: theme.colorScheme.error,
                    size: 32,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n?.healthSnapshotError ?? 'Could not load readings',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('health_snapshot_retry_button'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(110, 48),
                    ),
                    onPressed: () =>
                        ref.read(healthSnapshotProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l10n?.retry ?? 'Retry'),
                  ),
                ],
              ),
            ),
            data: (snapshot) {
              if (snapshot.isEmpty) {
                return Container(
                  key: const Key('health_snapshot_empty'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    children: [
                      Icon(
                        Icons.monitor_heart_outlined,
                        size: 44,
                        color: theme.colorScheme.primary.withValues(alpha: 0.6),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n?.noReadingsYet ?? 'No readings yet',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton.tonalIcon(
                          key: const Key('health_snapshot_add_button'),
                          onPressed: () => _openAddReading(context),
                          icon: const Icon(Icons.add_rounded, size: 22),
                          label: Text(
                            l10n?.addReading ?? 'Add reading',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return Column(
                key: const Key('health_snapshot_content'),
                children: [
                  _buildMetricRow(
                    context: context,
                    rowKey: const Key('snapshot_sugar_row'),
                    trendIconKey: const Key('sugar_trend_icon'),
                    icon: Icons.water_drop_outlined,
                    title: l10n?.latestSugarLabel ?? 'Sugar',
                    reading: snapshot.latestSugar,
                    trendDirection: snapshot.sugarTrend?.direction,
                    valueText: snapshot.latestSugar != null
                        ? '${formatSugarValue(snapshot.latestSugar!.value ?? 0, snapshot.latestSugar!.unit, locale: locale)} ${snapshot.latestSugar!.unit}'
                        : null,
                    locale: locale,
                    l10n: l10n,
                    theme: theme,
                    onTap: () => _openReadings(context),
                  ),
                  const SizedBox(height: 12),
                  _buildMetricRow(
                    context: context,
                    rowKey: const Key('snapshot_bp_row'),
                    trendIconKey: const Key('bp_trend_icon'),
                    icon: Icons.favorite_outline_rounded,
                    title: l10n?.latestBpLabel ?? 'Blood Pressure',
                    reading: snapshot.latestBp,
                    trendDirection: snapshot.bpTrend?.direction,
                    valueText: snapshot.latestBp != null
                        ? '${formatBpValue(snapshot.latestBp!.systolic ?? 0, snapshot.latestBp!.diastolic ?? 0, locale: locale)} ${snapshot.latestBp!.unit}'
                        : null,
                    locale: locale,
                    l10n: l10n,
                    theme: theme,
                    onTap: () => _openReadings(context),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.tonalIcon(
                      key: const Key('health_snapshot_add_button'),
                      onPressed: () => _openAddReading(context),
                      icon: const Icon(Icons.add_rounded, size: 22),
                      label: Text(
                        l10n?.addReading ?? 'Add reading',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMetricRow({
    required BuildContext context,
    required Key rowKey,
    required Key trendIconKey,
    required IconData icon,
    required String title,
    required ReadingModel? reading,
    required String? trendDirection,
    required String? valueText,
    required String locale,
    required AppLocalizations? l10n,
    required ThemeData theme,
    required VoidCallback onTap,
  }) {
    final timeStr = reading != null
        ? formatReadingDateTime(reading.measuredAt, locale: locale)
        : null;

    return InkWell(
      key: rowKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: theme.colorScheme.primary,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  if (valueText != null)
                    Text(
                      valueText,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: theme.colorScheme.onSurface,
                      ),
                    )
                  else
                    Text(
                      l10n?.noReadingsYet ?? 'No readings yet',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  if (timeStr != null && timeStr.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      l10n?.measuredAtLabel(timeStr) ?? 'Measured $timeStr',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (reading != null && trendDirection != null)
              _buildTrendArrow(
                key: trendIconKey,
                direction: trendDirection,
                l10n: l10n,
                theme: theme,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrendArrow({
    required Key key,
    required String direction,
    required AppLocalizations? l10n,
    required ThemeData theme,
  }) {
    final IconData icon;
    final String tooltip;
    switch (direction) {
      case 'up':
        icon = Icons.trending_up_rounded;
        tooltip = l10n?.trendUpTooltip ?? 'Trend: up';
        break;
      case 'down':
        icon = Icons.trending_down_rounded;
        tooltip = l10n?.trendDownTooltip ?? 'Trend: down';
        break;
      default:
        icon = Icons.trending_flat_rounded;
        tooltip = l10n?.trendStableTooltip ?? 'Trend: stable';
        break;
    }

    return Tooltip(
      message: tooltip,
      child: Container(
        key: key,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 20,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
