import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/widgets/trend_chart.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/metric_tile.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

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
    final colorScheme = theme.colorScheme;
    final locale = l10n?.localeName ?? 'bn';
    final selectedDays = ref.watch(guardianReadingsDaysProvider(patientId));
    final readingsAsync = ref.watch(guardianPatientReadingsProvider(patientId));

    // Prefer today's latest snapshot from status; fallback to newest in readings.
    final readingsData = readingsAsync.value;
    final sugarFromList =
        (readingsData != null && readingsData.sugar.readings.isNotEmpty)
            ? readingsData.sugar.readings.first
            : null;
    final bpFromList =
        (readingsData != null && readingsData.bp.readings.isNotEmpty)
            ? readingsData.bp.readings.first
            : null;

    final statusSugar = status?.today.latestSugar;
    final statusBp = status?.today.latestBp;

    final String? sugarValue;
    final String? sugarUnit;
    final String? sugarTimeStr;
    final String? sugarContext;
    if (statusSugar != null) {
      sugarValue = formatSugarValue(
        statusSugar.value,
        statusSugar.unit,
        locale: locale,
      );
      sugarUnit = statusSugar.unit;
      sugarTimeStr =
          formatReadingDateTime(statusSugar.measuredAt, locale: locale);
      sugarContext = statusSugar.context;
    } else if (sugarFromList != null) {
      sugarValue = formatSugarValue(
        sugarFromList.value ?? 0,
        sugarFromList.unit,
        locale: locale,
      );
      sugarUnit = sugarFromList.unit;
      sugarTimeStr =
          formatReadingDateTime(sugarFromList.measuredAt, locale: locale);
      sugarContext = sugarFromList.context;
    } else {
      sugarValue = null;
      sugarUnit = null;
      sugarTimeStr = null;
      sugarContext = null;
    }

    final String? bpValue;
    final String? bpUnit;
    final String? bpTimeStr;
    if (statusBp != null) {
      bpValue = formatBpValue(
        statusBp.systolic,
        statusBp.diastolic,
        locale: locale,
      );
      bpUnit = l10n?.unitMmHg ?? 'mmHg';
      bpTimeStr = formatReadingDateTime(statusBp.measuredAt, locale: locale);
    } else if (bpFromList != null) {
      bpValue = formatBpValue(
        bpFromList.systolic ?? 0,
        bpFromList.diastolic ?? 0,
        locale: locale,
      );
      bpUnit = bpFromList.unit;
      bpTimeStr = formatReadingDateTime(bpFromList.measuredAt, locale: locale);
    } else {
      bpValue = null;
      bpUnit = null;
      bpTimeStr = null;
    }

    final sugarContextText = _contextLabel(sugarContext, l10n);

    return Column(
      key: const Key('guardian_readings_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n?.latestReadingsTitle ?? 'Latest Readings & Trends',
          icon: Icons.monitor_heart_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Neutral Latest Sugar Card
        MetricTile(
          key: const Key('guardian_latest_sugar_tile'),
          icon: Icons.water_drop_outlined,
          label: l10n?.latestSugarLabel ?? 'Sugar',
          value: sugarValue ?? '—',
          unit: sugarValue != null ? sugarUnit : null,
          statusColor: null,
          trailing: sugarContextText.isNotEmpty
              ? StatusChip(
                  label: sugarContextText,
                  variant: StatusChipVariant.neutral,
                )
              : null,
          subtitle: sugarValue != null
              ? (sugarTimeStr != null && sugarTimeStr.isNotEmpty
                  ? (l10n?.measuredAtLabel(sugarTimeStr) ??
                      'Measured $sugarTimeStr')
                  : null)
              : (l10n?.noReadingsYet ?? 'No readings yet'),
        ),
        const SizedBox(height: AppSpacing.sm),

        // Neutral Latest BP Card
        MetricTile(
          key: const Key('guardian_latest_bp_tile'),
          icon: Icons.favorite_outline_rounded,
          label: l10n?.latestBpLabel ?? 'Blood Pressure',
          value: bpValue ?? '—',
          unit: bpValue != null ? bpUnit : null,
          statusColor: null,
          subtitle: bpValue != null
              ? (bpTimeStr != null && bpTimeStr.isNotEmpty
                  ? (l10n?.measuredAtLabel(bpTimeStr) ?? 'Measured $bpTimeStr')
                  : null)
              : (l10n?.noReadingsYet ?? 'No readings yet'),
        ),
        const SizedBox(height: AppSpacing.lg),

        // 7 / 30 Day Toggle
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            key: const Key('guardian_readings_days_toggle'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 48),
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
        const SizedBox(height: AppSpacing.md),

        readingsAsync.when(
          loading: () => AppCard(
            child: LoadingView(
              key: const Key('guardian_readings_loading'),
              message:
                  l10n?.loadingReadingsHistory ?? 'Loading reading history...',
            ),
          ),
          error: (err, _) {
            if (isForbiddenError(err)) {
              return const LoadingView(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              );
            }
            return AppCard(
              child: ErrorStateView(
                key: const Key('guardian_readings_error'),
                message: l10n?.failedToLoadReadingsHistory ??
                    'Failed to load reading history',
                retryLabel: l10n?.retry ?? 'Retry',
                retryButtonKey: const Key('guardian_readings_retry_button'),
                onRetry: () => ref
                    .read(guardianPatientReadingsProvider(patientId).notifier)
                    .refresh(),
              ),
            );
          },
          data: (data) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                key: const Key('guardian_sugar_trend_wrapper'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.water_drop_outlined,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          l10n?.sugarTrendTitle ?? 'Blood Sugar Trend',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TrendChart(
                    readings: data.sugar.readings,
                    readingType: 'sugar',
                    trend: data.sugar.trend,
                    selectedDays: data.days,
                    showDaysToggle: false,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Column(
                key: const Key('guardian_bp_trend_wrapper'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.favorite_outline_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          l10n?.bpTrendTitle ?? 'Blood Pressure Trend',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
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
    );
  }
}
