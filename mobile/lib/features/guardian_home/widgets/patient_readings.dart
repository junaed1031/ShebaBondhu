import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/widgets/trend_chart.dart';

/// Displays latest sugar & BP neutrally (no normal/high/low labels or
/// adherence colors) together with 7/30-day TrendChart widgets.
class PatientReadingsSection extends ConsumerWidget {
  final String patientId;
  final GuardianPatientStatusModel? status;

  const PatientReadingsSection({
    super.key,
    required this.patientId,
    required this.status,
  });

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
    final selectedDays = ref.watch(guardianReadingsDaysProvider(patientId));
    final readingsAsync = ref.watch(guardianPatientReadingsProvider(patientId));

    // Prefer today's latest snapshot from status; fallback to newest in readings.
    final readingsData = readingsAsync.value;
    final sugarFromList = (readingsData != null &&
            readingsData.sugar.readings.isNotEmpty)
        ? readingsData.sugar.readings.first
        : null;
    final bpFromList =
        (readingsData != null && readingsData.bp.readings.isNotEmpty)
            ? readingsData.bp.readings.first
            : null;

    final statusSugar = status?.today.latestSugar;
    final statusBp = status?.today.latestBp;

    final String? sugarDisplay;
    final String? sugarTimeStr;
    final String? sugarContext;
    if (statusSugar != null) {
      final val = formatSugarValue(
        statusSugar.value,
        statusSugar.unit,
        locale: locale,
      );
      sugarDisplay = '$val ${statusSugar.unit}';
      sugarTimeStr =
          formatReadingDateTime(statusSugar.measuredAt, locale: locale);
      sugarContext = statusSugar.context;
    } else if (sugarFromList != null) {
      final val = formatSugarValue(
        sugarFromList.value ?? 0,
        sugarFromList.unit,
        locale: locale,
      );
      sugarDisplay = '$val ${sugarFromList.unit}';
      sugarTimeStr =
          formatReadingDateTime(sugarFromList.measuredAt, locale: locale);
      sugarContext = sugarFromList.context;
    } else {
      sugarDisplay = null;
      sugarTimeStr = null;
      sugarContext = null;
    }

    final String? bpDisplay;
    final String? bpTimeStr;
    if (statusBp != null) {
      final bpVal = formatBpValue(
        statusBp.systolic,
        statusBp.diastolic,
        locale: locale,
      );
      bpDisplay = '$bpVal ${l10n?.unitMmHg ?? 'mmHg'}';
      bpTimeStr = formatReadingDateTime(statusBp.measuredAt, locale: locale);
    } else if (bpFromList != null) {
      final bpVal = formatBpValue(
        bpFromList.systolic ?? 0,
        bpFromList.diastolic ?? 0,
        locale: locale,
      );
      bpDisplay = '$bpVal ${bpFromList.unit}';
      bpTimeStr = formatReadingDateTime(bpFromList.measuredAt, locale: locale);
    } else {
      bpDisplay = null;
      bpTimeStr = null;
    }

    return Container(
      key: const Key('guardian_readings_section'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n?.latestReadingsTitle ?? 'Latest Readings & Trends',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Neutral Latest Sugar Card
          _NeutralReadingTile(
            tileKey: const Key('guardian_latest_sugar_tile'),
            icon: Icons.water_drop_outlined,
            title: l10n?.latestSugarLabel ?? 'Sugar',
            valueText: sugarDisplay,
            contextText: _contextLabel(sugarContext, l10n),
            timeStr: sugarTimeStr,
            l10n: l10n,
          ),
          const SizedBox(height: 10),

          // Neutral Latest BP Card
          _NeutralReadingTile(
            tileKey: const Key('guardian_latest_bp_tile'),
            icon: Icons.favorite_outline_rounded,
            title: l10n?.latestBpLabel ?? 'Blood Pressure',
            valueText: bpDisplay,
            contextText: '',
            timeStr: bpTimeStr,
            l10n: l10n,
          ),

          const SizedBox(height: 18),

          // 7 / 30 Day Toggle
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              key: const Key('guardian_readings_days_toggle'),
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                minimumSize: const Size(0, 48),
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
              selected: {selectedDays},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  ref
                      .read(guardianReadingsDaysProvider(patientId).notifier)
                      .setDays(selection.first);
                }
              },
            ),
          ),

          const SizedBox(height: 16),

          readingsAsync.when(
            loading: () => Container(
              key: const Key('guardian_readings_loading'),
              padding: const EdgeInsets.symmetric(vertical: 28),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const CircularProgressIndicator(strokeWidth: 2.5),
                  const SizedBox(height: 12),
                  Text(
                    l10n?.loadingReadingsHistory ??
                        'Loading reading history...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            error: (err, _) {
              if (isForbiddenError(err)) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Container(
                key: const Key('guardian_readings_error'),
                padding: const EdgeInsets.symmetric(vertical: 20),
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
                      l10n?.failedToLoadReadingsHistory ??
                          'Failed to load reading history',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('guardian_readings_retry_button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 48),
                      ),
                      onPressed: () => ref
                          .read(guardianPatientReadingsProvider(patientId)
                              .notifier)
                          .refresh(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(l10n?.retry ?? 'Retry'),
                    ),
                  ],
                ),
              );
            },
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  key: const Key('guardian_sugar_trend_wrapper'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        l10n?.sugarTrendTitle ?? 'Blood Sugar Trend',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    TrendChart(
                      readings: data.sugar.readings,
                      readingType: 'sugar',
                      trend: data.sugar.trend,
                      selectedDays: data.days,
                      showDaysToggle: false,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Column(
                  key: const Key('guardian_bp_trend_wrapper'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        l10n?.bpTrendTitle ?? 'Blood Pressure Trend',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    TrendChart(
                      readings: data.bp.readings,
                      readingType: 'bp',
                      trend: data.bp.trend,
                      selectedDays: data.days,
                      showDaysToggle: false,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NeutralReadingTile extends StatelessWidget {
  final Key tileKey;
  final IconData icon;
  final String title;
  final String? valueText;
  final String contextText;
  final String? timeStr;
  final AppLocalizations? l10n;

  const _NeutralReadingTile({
    required this.tileKey,
    required this.icon,
    required this.title,
    required this.valueText,
    required this.contextText,
    required this.timeStr,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: tileKey,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary, size: 24),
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
                    valueText!,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                      color: theme.colorScheme.onSurface,
                    ),
                  )
                else
                  Text(
                    l10n?.noReadingsYet ?? 'No readings yet',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 15,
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
                if (timeStr != null && timeStr!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    l10n?.measuredAtLabel(timeStr!) ?? 'Measured $timeStr',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
