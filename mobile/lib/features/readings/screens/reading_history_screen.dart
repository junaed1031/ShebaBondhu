import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';
import 'package:sheba_bondhu/features/readings/widgets/trend_chart.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/metric_tile.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class ReadingHistoryScreen extends ConsumerWidget {
  const ReadingHistoryScreen({super.key});

  String _contextLabel(String? contextValue, AppLocalizations? l10n) {
    switch (contextValue) {
      case 'fasting':
        return l10n?.contextFasting ?? 'Fasting';
      case 'after_meal':
        return l10n?.contextAfterMeal ?? 'After meal';
      case 'random':
        return l10n?.contextRandom ?? 'Random';
      default:
        return '';
    }
  }

  ({
    String label,
    StatusChipVariant variant,
    Color statusColor,
    IconData icon,
  }) _readingStatus(
    BuildContext context,
    ReadingModel reading,
    AppLocalizations? l10n,
  ) {
    final appColors = context.appColors;
    String label;
    StatusChipVariant variant;
    Color statusColor;
    IconData icon;

    if (reading.type == 'sugar') {
      final mgDl = convertSugarValue(
        reading.value ?? 0.0,
        reading.unit,
        'mg/dL',
      );
      final normalMax = reading.context == 'fasting' ? 100.0 : 140.0;
      if (mgDl < 70.0) {
        label = l10n?.readingStatusLow ?? 'Low';
        variant = StatusChipVariant.warning;
        statusColor = appColors.warning;
        icon = Icons.arrow_downward_rounded;
      } else if (mgDl <= normalMax) {
        label = l10n?.readingStatusNormal ?? 'Normal';
        variant = StatusChipVariant.success;
        statusColor = appColors.success;
        icon = Icons.check_circle_outline_rounded;
      } else if (mgDl >= 200.0) {
        label = l10n?.readingStatusHigh ?? 'High';
        variant = StatusChipVariant.danger;
        statusColor = appColors.danger;
        icon = Icons.arrow_upward_rounded;
      } else {
        label = l10n?.readingStatusHigh ?? 'High';
        variant = StatusChipVariant.warning;
        statusColor = appColors.warning;
        icon = Icons.arrow_upward_rounded;
      }
    } else {
      final sys = reading.systolic ?? 0;
      final dia = reading.diastolic ?? 0;
      if (sys < 90 || dia < 60) {
        label = l10n?.readingStatusLow ?? 'Low';
        variant = StatusChipVariant.warning;
        statusColor = appColors.warning;
        icon = Icons.arrow_downward_rounded;
      } else if (sys < 130 && dia < 85) {
        label = l10n?.readingStatusNormal ?? 'Normal';
        variant = StatusChipVariant.success;
        statusColor = appColors.success;
        icon = Icons.check_circle_outline_rounded;
      } else if (sys >= 140 || dia >= 90) {
        label = l10n?.readingStatusHigh ?? 'High';
        variant = StatusChipVariant.danger;
        statusColor = appColors.danger;
        icon = Icons.arrow_upward_rounded;
      } else {
        label = l10n?.readingStatusHigh ?? 'High';
        variant = StatusChipVariant.warning;
        statusColor = appColors.warning;
        icon = Icons.arrow_upward_rounded;
      }
    }

    if (reading.severity == 'red') {
      variant = StatusChipVariant.danger;
      statusColor = appColors.danger;
    } else if (reading.severity == 'yellow' &&
        variant == StatusChipVariant.success) {
      variant = StatusChipVariant.warning;
      statusColor = appColors.warning;
    }

    return (
      label: label,
      variant: variant,
      statusColor: statusColor,
      icon: icon,
    );
  }

  String _formattedRawValue(ReadingModel reading, String locale) {
    if (reading.type == 'sugar') {
      return formatSugarValue(
        reading.value ?? 0.0,
        reading.unit,
        locale: locale,
      );
    }
    return formatBpValue(
      reading.systolic ?? 0,
      reading.diastolic ?? 0,
      locale: locale,
    );
  }

  void _openAddReading(BuildContext context, String type) {
    try {
      context.push('/readings/add?type=$type');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final filter = ref.watch(readingFilterProvider);
    final historyAsync = ref.watch(readingHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.readingsHistoryTitle ?? 'Readings'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('history_add_reading_fab'),
        onPressed: () => _openAddReading(context, filter.type),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n?.addReading ?? 'Add reading'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      key: const Key('history_type_filter'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      segments: [
                        ButtonSegment<String>(
                          value: 'sugar',
                          icon: const Icon(Icons.water_drop_outlined),
                          label: Text(l10n?.readingTypeSugar ?? 'Sugar'),
                        ),
                        ButtonSegment<String>(
                          value: 'bp',
                          icon: const Icon(Icons.favorite_outline_rounded),
                          label: Text(l10n?.readingTypeBp ?? 'Blood pressure'),
                        ),
                      ],
                      selected: {filter.type},
                      onSelectionChanged: (selection) {
                        if (selection.isNotEmpty) {
                          ref
                              .read(readingFilterProvider.notifier)
                              .setType(selection.first);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      key: const Key('history_days_filter'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      segments: [
                        ButtonSegment<int>(
                          value: 7,
                          label: Text(l10n?.days7Filter ?? '7 days'),
                        ),
                        ButtonSegment<int>(
                          value: 30,
                          label: Text(l10n?.days30Filter ?? '30 days'),
                        ),
                      ],
                      selected: {filter.days},
                      onSelectionChanged: (selection) {
                        if (selection.isNotEmpty) {
                          ref
                              .read(readingFilterProvider.notifier)
                              .setDays(selection.first);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    ref.read(readingHistoryProvider.notifier).refresh(),
                child: historyAsync.when(
                  loading: () => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      KeyedSubtree(
                        key: const Key('reading_history_loading'),
                        child: LoadingView(
                          message: l10n?.loadingReadingsHistory ??
                              'Loading reading history...',
                        ),
                      ),
                    ],
                  ),
                  error: (err, stack) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      KeyedSubtree(
                        key: const Key('reading_history_error'),
                        child: ErrorStateView(
                          message: l10n?.failedToLoadReadingsHistory ??
                              'Failed to load reading history',
                          retryLabel: l10n?.retry,
                          retryButtonKey: const Key(
                            'reading_history_retry_button',
                          ),
                          onRetry: () => ref
                              .read(readingHistoryProvider.notifier)
                              .refresh(),
                        ),
                      ),
                    ],
                  ),
                  data: (response) {
                    final groups = groupReadingsByDay(response.readings);
                    final latest =
                        groups.isNotEmpty ? groups.first.readings.first : null;
                    final latestStatus = latest != null
                        ? _readingStatus(context, latest, l10n)
                        : null;

                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xxl * 3,
                      ),
                      children: [
                        if (latest != null && latestStatus != null) ...[
                          MetricTile(
                            label: l10n?.readingLatestLabel ?? 'Latest reading',
                            value: _formattedRawValue(latest, locale),
                            unit: latest.unit,
                            statusColor: latestStatus.statusColor,
                            icon: latest.type == 'sugar'
                                ? Icons.water_drop_outlined
                                : Icons.favorite_outline_rounded,
                            subtitle: formatReadingDateTime(
                              latest.measuredAt,
                              locale: locale,
                            ),
                            trailing: StatusChip(
                              label: latestStatus.label,
                              variant: latestStatus.variant,
                              icon: latestStatus.icon,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        TrendChart(
                          readings: response.readings,
                          readingType: filter.type,
                          trend: response.trend,
                          selectedDays: filter.days,
                          showDaysToggle: false,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        if (groups.isEmpty)
                          KeyedSubtree(
                            key: const Key('reading_history_empty'),
                            child: EmptyStateView(
                              icon: Icons.monitor_heart_outlined,
                              title: l10n?.noHistoryReadings ??
                                  'No readings recorded in this period',
                              actionLabel: l10n?.addReading ?? 'Add reading',
                              actionIcon: Icons.add_rounded,
                              onAction: () =>
                                  _openAddReading(context, filter.type),
                            ),
                          )
                        else
                          for (final group in groups)
                            _buildDayGroup(
                              context: context,
                              theme: theme,
                              l10n: l10n,
                              locale: locale,
                              group: group,
                            ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayGroup({
    required BuildContext context,
    required ThemeData theme,
    required AppLocalizations? l10n,
    required String locale,
    required ReadingDayGroup group,
  }) {
    return Padding(
      key: Key('reading_day_group_${group.dateKey}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: formatReadingDate(group.date, locale: locale),
            padding: const EdgeInsets.only(
              left: AppSpacing.xs,
              bottom: AppSpacing.sm,
            ),
          ),
          for (final reading in group.readings)
            _buildReadingTile(
              context: context,
              theme: theme,
              l10n: l10n,
              locale: locale,
              reading: reading,
            ),
        ],
      ),
    );
  }

  Widget _buildReadingTile({
    required BuildContext context,
    required ThemeData theme,
    required AppLocalizations? l10n,
    required String locale,
    required ReadingModel reading,
  }) {
    final dt = parseReadingMeasuredAtDhaka(reading.measuredAt);
    final timeLabel =
        dt != null ? formatReadingTime(dt, locale: locale) : '';

    final formattedValue = _formattedRawValue(reading, locale);
    final valueDisplay = '$formattedValue ${reading.unit}';
    final contextText = _contextLabel(reading.context, l10n);
    final status = _readingStatus(context, reading, l10n);

    return AppCard(
      key: Key('reading_item_${reading.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: AppRadius.buttonBorder,
            ),
            child: Icon(
              reading.type == 'sugar'
                  ? Icons.water_drop_outlined
                  : Icons.favorite_outline_rounded,
              color: theme.colorScheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  valueDisplay,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusChip(
                      label: status.label,
                      variant: status.variant,
                      icon: status.icon,
                    ),
                    if (contextText.isNotEmpty)
                      StatusChip(
                        label: contextText,
                        variant: StatusChipVariant.neutral,
                      ),
                  ],
                ),
                if (reading.notes != null &&
                    reading.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    reading.notes!.trim(),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (timeLabel.isNotEmpty) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              timeLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
