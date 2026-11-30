import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';

class AdherenceChart extends ConsumerWidget {
  final AsyncValue<WeeklyAdherenceResponseModel>? adherenceOverride;
  final VoidCallback? onRetry;

  const AdherenceChart({super.key, this.adherenceOverride, this.onRetry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final AsyncValue<WeeklyAdherenceResponseModel> adherenceAsync =
        adherenceOverride ?? ref.watch(weeklyAdherenceProvider);

    return Container(
      key: const Key('weekly_adherence_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
      child: adherenceAsync.when(
        loading: () => Container(
          key: const Key('adherence_loading_state'),
          padding: const EdgeInsets.symmetric(vertical: 36),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(height: 12),
              Text(
                l10n?.loadingAdherence ?? 'Loading weekly adherence...',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        error: (err, stack) => Container(
          key: const Key('adherence_error_state'),
          padding: const EdgeInsets.symmetric(vertical: 24),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                color: theme.colorScheme.error,
                size: 32,
              ),
              const SizedBox(height: 8),
              Text(
                l10n?.failedToLoadAdherence ?? 'Failed to load adherence data',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('adherence_retry_button'),
                onPressed:
                    onRetry ??
                    () => ref.read(weeklyAdherenceProvider.notifier).refresh(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l10n?.retry ?? 'Retry'),
              ),
            ],
          ),
        ),
        data: (adherence) {
          if (adherence.days.isEmpty) {
            return Container(
              key: const Key('adherence_empty_state'),
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 40,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l10n?.noAdherenceData ??
                        'No adherence data available for the last 7 days',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            );
          }

          final displayDays = adherence.days.reversed.toList();
          final avgPct = adherence.averagePct;
          final avgPctText = avgPct != null
              ? (l10n?.weeklyAdherenceAverage(avgPct.toStringAsFixed(0)) ??
                    'Average: ${avgPct.toStringAsFixed(0)}%')
              : '--';

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with Title & Overall Percentage
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          Icons.insights_rounded,
                          color: theme.colorScheme.primary,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.weeklyAdherenceTitle ?? 'Weekly Adherence',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            avgPctText,
                            key: const Key('weekly_adherence_percentage_text'),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Bar Chart
              SizedBox(
                height: 190,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: 100,
                    minY: 0,
                    barTouchData: BarTouchData(
                      enabled: true,
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final day = displayDays[group.x.toInt()];
                          final pctStr = day.adherencePct != null
                              ? '${day.adherencePct}%'
                              : '0%';
                          return BarTooltipItem(
                            '${day.date}\n$pctStr',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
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
                          reservedSize: 34,
                          interval: 50,
                          getTitlesWidget: (value, meta) {
                            if (value == 0) {
                              return Text(
                                '0%',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              );
                            }
                            if (value == 50) {
                              return Text(
                                '50%',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              );
                            }
                            if (value == 100) {
                              return Text(
                                '100%',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final index = value.toInt();
                            if (index < 0 || index >= displayDays.length) {
                              return const SizedBox.shrink();
                            }
                            final day = displayDays[index];
                            final dt = DateTime.tryParse(day.date);
                            String label = '';
                            if (dt != null) {
                              try {
                                label = DateFormat(
                                  'E',
                                  l10n?.localeName ?? 'en',
                                ).format(dt);
                              } catch (_) {
                                label = '${dt.day}';
                              }
                            }
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurfaceVariant,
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
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.5,
                        ),
                        strokeWidth: 1,
                        dashArray: [4, 4],
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    barGroups: List.generate(displayDays.length, (index) {
                      final day = displayDays[index];
                      final val = (day.adherencePct ?? 0).toDouble();

                      Color color;
                      switch (day.status.toLowerCase()) {
                        case 'green':
                          color = Colors.green.shade600;
                          break;
                        case 'yellow':
                          color = Colors.amber.shade700;
                          break;
                        case 'red':
                          color = Colors.red.shade600;
                          break;
                        default:
                          color = Colors.green.shade600;
                      }

                      return BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: val,
                            color: color,
                            width: 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            backDrawRodData: BackgroundBarChartRodData(
                              show: true,
                              toY: 100,
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.4),
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
