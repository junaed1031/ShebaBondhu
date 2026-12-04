import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class AdherenceChart extends ConsumerWidget {
  final AsyncValue<WeeklyAdherenceResponseModel>? adherenceOverride;
  final VoidCallback? onRetry;

  const AdherenceChart({super.key, this.adherenceOverride, this.onRetry});

  String _weekdayShortLabel(DateTime dt, AppLocalizations l10n) {
    switch (dt.weekday) {
      case DateTime.monday:
        return l10n.weekdayMonShort;
      case DateTime.tuesday:
        return l10n.weekdayTueShort;
      case DateTime.wednesday:
        return l10n.weekdayWedShort;
      case DateTime.thursday:
        return l10n.weekdayThuShort;
      case DateTime.friday:
        return l10n.weekdayFriShort;
      case DateTime.saturday:
        return l10n.weekdaySatShort;
      case DateTime.sunday:
        return l10n.weekdaySunShort;
      default:
        return localizeDigits('${dt.day}', l10n.localeName);
    }
  }

  Color _statusColor(String status, AppColors appColors) {
    switch (status.toLowerCase()) {
      case 'green':
        return appColors.success;
      case 'yellow':
        return appColors.warning;
      case 'red':
        return appColors.danger;
      default:
        return appColors.success;
    }
  }

  Color _averageColor(double? avgPct, AppColors appColors, ColorScheme colors) {
    if (avgPct == null) return colors.primary;
    if (avgPct >= 80) return appColors.success;
    if (avgPct >= 50) return appColors.warning;
    return appColors.danger;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = l10n.localeName;

    final AsyncValue<WeeklyAdherenceResponseModel> adherenceAsync =
        adherenceOverride ?? ref.watch(weeklyAdherenceProvider);

    return AppCard(
      key: const Key('weekly_adherence_card'),
      child: adherenceAsync.when(
        loading: () => LoadingView(
          key: const Key('adherence_loading_state'),
          message: l10n.loadingAdherence,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
        ),
        error: (err, stack) => ErrorStateView(
          key: const Key('adherence_error_state'),
          message: l10n.failedToLoadAdherence,
          retryButtonKey: const Key('adherence_retry_button'),
          onRetry:
              onRetry ??
              () => ref.read(weeklyAdherenceProvider.notifier).refresh(),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        ),
        data: (adherence) {
          if (adherence.days.isEmpty) {
            return EmptyStateView(
              key: const Key('adherence_empty_state'),
              icon: Icons.bar_chart_rounded,
              title: l10n.noAdherenceData,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            );
          }

          final displayDays = adherence.days.reversed.toList();
          final avgPct = adherence.averagePct;
          final avgPctText = avgPct != null
              ? l10n.weeklyAdherenceAverage(
                  localizeDigits(avgPct.toStringAsFixed(0), locale),
                )
              : '--';
          final avgColor = _averageColor(avgPct, appColors, colorScheme);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with Title & Overall Percentage
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: AppRadius.buttonBorder,
                    ),
                    child: Icon(
                      Icons.insights_rounded,
                      color: colorScheme.onPrimaryContainer,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.weeklyAdherenceTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          avgPctText,
                          key: const Key('weekly_adherence_percentage_text'),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: avgColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),

              // Bar Chart
              SizedBox(
                height: 170,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: 100,
                    minY: 0,
                    barTouchData: BarTouchData(
                      enabled: true,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => colorScheme.inverseSurface,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final day = displayDays[group.x.toInt()];
                          final pctStr = localizeDigits(
                            '${day.adherencePct ?? 0}%',
                            locale,
                          );
                          final dateStr = localizeDigits(day.date, locale);
                          return BarTooltipItem(
                            '$dateStr\n$pctStr',
                            (theme.textTheme.labelMedium ?? const TextStyle())
                                .copyWith(
                                  color: colorScheme.onInverseSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                          );
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      show: true,
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 40,
                          interval: 50,
                          getTitlesWidget: (value, meta) {
                            if (value != 0 && value != 50 && value != 100) {
                              return const SizedBox.shrink();
                            }
                            return Text(
                              localizeDigits('${value.toInt()}%', locale),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 32,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= displayDays.length) {
                              return const SizedBox.shrink();
                            }
                            final day = displayDays[index];
                            final dt = DateTime.tryParse(day.date);
                            final label = dt != null
                                ? _weekdayShortLabel(dt, l10n)
                                : '';
                            return SideTitleWidget(
                              meta: meta,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: 50,
                      getDrawingHorizontalLine: (value) => FlLine(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: isDark ? 0.45 : 1.0,
                        ),
                        strokeWidth: 1,
                        dashArray: [4, 4],
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    barGroups: List.generate(displayDays.length, (index) {
                      final day = displayDays[index];
                      final val = (day.adherencePct ?? 0).toDouble();
                      final barColor = _statusColor(day.status, appColors);

                      return BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: val,
                            color: barColor,
                            width: 20,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(AppRadius.chip),
                            ),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: 100,
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: isDark ? 0.45 : 0.85),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.md),
              const Divider(),
              const SizedBox(height: AppSpacing.sm),

              // Legend
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.sm,
                children: [
                  _LegendItem(
                    color: appColors.success,
                    label: l10n.adherenceLegendGood,
                  ),
                  _LegendItem(
                    color: appColors.warning,
                    label: l10n.adherenceLegendModerate,
                  ),
                  _LegendItem(
                    color: appColors.danger,
                    label: l10n.adherenceLegendPoor,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: AppSpacing.md,
          height: AppSpacing.md,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppSpacing.xs),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}
