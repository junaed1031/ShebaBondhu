import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';
import 'package:sheba_bondhu/features/readings/widgets/trend_chart.dart';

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final filter = ref.watch(readingFilterProvider);
    final historyAsync = ref.watch(readingHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.readingsHistoryTitle ?? 'Readings',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('history_add_reading_fab'),
        onPressed: () {
          try {
            context.push('/readings/add?type=${filter.type}');
          } catch (_) {}
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(
          l10n?.addReading ?? 'Add reading',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      key: const Key('history_type_filter'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: const TextStyle(
                          fontSize: 16,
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
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<int>(
                      key: const Key('history_days_filter'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        textStyle: const TextStyle(
                          fontSize: 15,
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
                      Container(
                        key: const Key('reading_history_loading'),
                        padding: const EdgeInsets.symmetric(vertical: 80),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(
                              l10n?.loadingReadingsHistory ??
                                  'Loading reading history...',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  error: (err, stack) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      Container(
                        key: const Key('reading_history_error'),
                        padding: const EdgeInsets.symmetric(vertical: 48),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n?.failedToLoadReadingsHistory ??
                                  'Failed to load reading history',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.error,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton.tonalIcon(
                              key: const Key('reading_history_retry_button'),
                              onPressed: () => ref
                                  .read(readingHistoryProvider.notifier)
                                  .refresh(),
                              icon: const Icon(Icons.refresh_rounded),
                              label: Text(l10n?.retry ?? 'Retry'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(120, 48),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  data: (response) {
                    final groups = groupReadingsByDay(response.readings);
                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: [
                        TrendChart(
                          readings: response.readings,
                          readingType: filter.type,
                          trend: response.trend,
                          selectedDays: filter.days,
                          showDaysToggle: false,
                        ),
                        const SizedBox(height: 20),
                        if (groups.isEmpty)
                          Container(
                            key: const Key('reading_history_empty'),
                            padding: const EdgeInsets.symmetric(
                              vertical: 36,
                              horizontal: 16,
                            ),
                            alignment: Alignment.center,
                            child: Column(
                              children: [
                                Icon(
                                  Icons.monitor_heart_outlined,
                                  size: 48,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  l10n?.noHistoryReadings ??
                                      'No readings recorded in this period',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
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
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              formatReadingDate(group.date, locale: locale),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          for (final reading in group.readings)
            _buildReadingTile(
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
    required ThemeData theme,
    required AppLocalizations? l10n,
    required String locale,
    required ReadingModel reading,
  }) {
    final dt = parseReadingMeasuredAtDhaka(reading.measuredAt);
    final timeLabel =
        dt != null ? formatReadingTime(dt, locale: locale) : '';

    final String valueDisplay;
    if (reading.type == 'sugar') {
      final formattedVal = formatSugarValue(
        reading.value ?? 0.0,
        reading.unit,
        locale: locale,
      );
      valueDisplay = '$formattedVal ${reading.unit}';
    } else {
      final formattedBp = formatBpValue(
        reading.systolic ?? 0,
        reading.diastolic ?? 0,
        locale: locale,
      );
      valueDisplay = '$formattedBp ${reading.unit}';
    }

    final contextText = _contextLabel(reading.context, l10n);

    return Container(
      key: Key('reading_item_${reading.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              reading.type == 'sugar'
                  ? Icons.water_drop_outlined
                  : Icons.favorite_outline_rounded,
              color: theme.colorScheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  valueDisplay,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 20,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (contextText.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      contextText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (reading.notes != null && reading.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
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
          if (timeLabel.isNotEmpty)
            Text(
              timeLabel,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}
