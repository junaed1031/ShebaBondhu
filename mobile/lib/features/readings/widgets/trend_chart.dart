import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';

class TrendChart extends StatelessWidget {
  final List<ReadingModel> readings;
  final String readingType; // 'sugar' | 'bp'
  final ReadingTrendModel? trend;
  final int selectedDays;
  final ValueChanged<int>? onDaysChanged;
  final bool showDaysToggle;

  const TrendChart({
    super.key,
    required this.readings,
    required this.readingType,
    this.trend,
    this.selectedDays = 7,
    this.onDaysChanged,
    this.showDaysToggle = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final locale = l10n?.localeName ?? 'bn';

    // Sort newest first to identify latest unit, then reverse to chronological.
    final sortedDesc = List<ReadingModel>.from(readings)
      ..sort((a, b) {
        final dtA =
            parseReadingMeasuredAtDhaka(a.measuredAt) ?? DateTime(1970, 1, 1);
        final dtB =
            parseReadingMeasuredAtDhaka(b.measuredAt) ?? DateTime(1970, 1, 1);
        return dtB.compareTo(dtA);
      });
    final chronological = sortedDesc.reversed.toList();

    final latestUnit = readingType == 'sugar'
        ? (sortedDesc.isNotEmpty && sortedDesc.first.unit.isNotEmpty
            ? sortedDesc.first.unit
            : (trend?.unit ?? 'mg/dL'))
        : 'mmHg';

    final axisLabel = readingType == 'sugar'
        ? (l10n?.sugarAxisLabel(latestUnit) ?? 'Sugar ($latestUnit)')
        : (l10n?.bpAxisLabel ?? 'BP (mmHg)');

    String? avgText;
    if (trend?.average != null && chronological.isNotEmpty) {
      if (readingType == 'sugar') {
        final formattedAvg = formatSugarValue(
          trend!.average!,
          latestUnit,
          locale: locale,
        );
        avgText = l10n?.readingAverageStat('$formattedAvg $latestUnit') ??
            'Avg: $formattedAvg $latestUnit';
      } else if (trend?.diastolic != null) {
        final formattedBpAvg = formatBpValue(
          trend!.average!.round(),
          trend!.diastolic!.average.round(),
          locale: locale,
        );
        avgText = l10n?.readingAverageStat('$formattedBpAvg mmHg') ??
            'Avg: $formattedBpAvg mmHg';
      }
    }

    return KeyedSubtree(
      key: const Key('reading_trend_chart_card'),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n?.trendChartTitle ?? 'Trend',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (avgText != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          avgText,
                          key: const Key('trend_chart_avg_text'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (showDaysToggle)
                  SegmentedButton<int>(
                    key: const Key('trend_days_toggle'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      visualDensity: VisualDensity.compact,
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
                        onDaysChanged?.call(selection.first);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (chronological.isEmpty)
              Container(
                key: const Key('trend_chart_empty_state'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.show_chart_rounded,
                      size: 42,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.55,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      l10n?.noTrendData ?? 'No readings in this period',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else ...[
              Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.xs,
                children: [
                  if (readingType == 'bp') ...[
                    _LegendDot(
                      color: theme.colorScheme.primary,
                      label: l10n?.systolicLegend ?? 'Systolic',
                    ),
                    _LegendDot(
                      color: theme.colorScheme.tertiary,
                      label: l10n?.diastolicLegend ?? 'Diastolic',
                    ),
                  ],
                  _LegendDot(
                    color: appColors.success.withValues(alpha: 0.35),
                    label: l10n?.normalRangeLegend ?? 'Normal range',
                    isBand: true,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                key: const Key('trend_line_chart'),
                height: 220,
                child: _buildLineChart(
                  context: context,
                  theme: theme,
                  appColors: appColors,
                  locale: locale,
                  chronological: chronological,
                  latestUnit: latestUnit,
                  axisLabel: axisLabel,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLineChart({
    required BuildContext context,
    required ThemeData theme,
    required AppColors appColors,
    required String locale,
    required List<ReadingModel> chronological,
    required String latestUnit,
    required String axisLabel,
  }) {
    final primaryLineColor = theme.colorScheme.primary;
    final secondaryLineColor = theme.colorScheme.tertiary;

    final List<FlSpot> primarySpots = [];
    final List<FlSpot> secondarySpots = [];
    final List<double> allYValues = [];

    for (int i = 0; i < chronological.length; i++) {
      final reading = chronological[i];
      if (readingType == 'sugar') {
        final rawVal = reading.value ?? 0.0;
        final converted = convertSugarValue(rawVal, reading.unit, latestUnit);
        primarySpots.add(FlSpot(i.toDouble(), converted));
        allYValues.add(converted);
      } else {
        final sys = (reading.systolic ?? 0).toDouble();
        final dia = (reading.diastolic ?? 0).toDouble();
        primarySpots.add(FlSpot(i.toDouble(), sys));
        secondarySpots.add(FlSpot(i.toDouble(), dia));
        allYValues.add(sys);
        allYValues.add(dia);
      }
    }

    final rawMinY = allYValues.reduce(math.min);
    final rawMaxY = allYValues.reduce(math.max);
    final spread = (rawMaxY - rawMinY).abs();
    final minPadding =
        (readingType == 'sugar' && latestUnit == 'mmol/L') ? 1.0 : 10.0;
    final pad = spread > 0 ? math.max(spread * 0.2, minPadding * 0.5) : minPadding;
    final minY = math.max(0.0, (rawMinY - pad).floorToDouble());
    final maxY = (rawMaxY + pad).ceilToDouble();
    final safeRange = math.max(1.0, maxY - minY);
    final yInterval = math.max(1.0, (safeRange / 4).ceilToDouble());

    final n = chronological.length;
    final minX = n == 1 ? -0.5 : 0.0;
    final maxX = n == 1 ? 0.5 : (n - 1).toDouble();
    final labelDecimals =
        (readingType == 'sugar' && latestUnit == 'mmol/L') ? 1 : 0;

    final bandColor = appColors.success.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.16 : 0.12,
    );
    final horizontalBands = <HorizontalRangeAnnotation>[];
    void addBand(double rawLow, double rawHigh) {
      final y1 = math.max(minY, rawLow);
      final y2 = math.min(maxY, rawHigh);
      if (y2 > y1) {
        horizontalBands.add(
          HorizontalRangeAnnotation(
            y1: y1,
            y2: y2,
            color: bandColor,
          ),
        );
      }
    }

    if (readingType == 'sugar') {
      addBand(
        convertSugarValue(70.0, 'mg/dL', latestUnit),
        convertSugarValue(140.0, 'mg/dL', latestUnit),
      );
    } else {
      addBand(60.0, 80.0);
      addBand(90.0, 120.0);
    }

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: minY,
        maxY: maxY,
        rangeAnnotations: RangeAnnotations(
          horizontalRangeAnnotations: horizontalBands,
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (value) => FlLine(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            strokeWidth: 1,
            dashArray: const [4, 4],
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border(
            left: BorderSide(
              color: theme.colorScheme.outlineVariant,
            ),
            bottom: BorderSide(
              color: theme.colorScheme.outlineVariant,
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => theme.colorScheme.inverseSurface,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final valText = formatReadingNumber(
                  spot.y,
                  locale: locale,
                  maxDecimals: labelDecimals,
                );
                return LineTooltipItem(
                  '$valText $latestUnit',
                  theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onInverseSurface,
                        fontWeight: FontWeight.bold,
                      ) ??
                      TextStyle(
                        color: theme.colorScheme.onInverseSurface,
                        fontWeight: FontWeight.bold,
                      ),
                );
              }).toList();
            },
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: Text(
              axisLabel,
              key: const Key('trend_chart_y_axis_label'),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            axisNameSize: 24,
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              interval: yInterval,
              getTitlesWidget: (value, meta) {
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    formatReadingNumber(
                      value,
                      locale: locale,
                      maxDecimals: labelDecimals,
                    ),
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final rounded = value.round();
                if ((value - rounded).abs() > 0.01) {
                  return const SizedBox.shrink();
                }
                if (rounded < 0 || rounded >= chronological.length) {
                  return const SizedBox.shrink();
                }
                if (!_shouldShowXLabel(rounded, chronological.length)) {
                  return const SizedBox.shrink();
                }
                final dt = parseReadingMeasuredAtDhaka(
                  chronological[rounded].measuredAt,
                );
                if (dt == null) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    formatReadingShortDate(dt, locale: locale),
                    maxLines: 1,
                    softWrap: false,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: primarySpots,
            isCurved: false,
            color: primaryLineColor,
            barWidth: 3,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 4,
                color: bar.color ?? primaryLineColor,
                strokeWidth: 2,
                strokeColor: theme.colorScheme.surface,
              ),
            ),
            belowBarData: BarAreaData(show: false),
          ),
          if (readingType == 'bp')
            LineChartBarData(
              spots: secondarySpots,
              isCurved: false,
              color: secondaryLineColor,
              barWidth: 3,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, bar, index) =>
                    FlDotCirclePainter(
                  radius: 4,
                  color: bar.color ?? secondaryLineColor,
                  strokeWidth: 2,
                  strokeColor: theme.colorScheme.surface,
                ),
              ),
              belowBarData: BarAreaData(show: false),
            ),
        ],
      ),
    );
  }

  bool _shouldShowXLabel(int index, int count) {
    if (count <= 4) return true;
    if (index == 0 || index == count - 1) return true;
    final step = (count / 3).ceil();
    return index % step == 0 && (count - 1 - index) >= (step / 2).floor();
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final bool isBand;

  const _LegendDot({
    required this.color,
    required this.label,
    this.isBand = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: isBand ? 14 : 12,
          height: isBand ? 10 : 12,
          decoration: BoxDecoration(
            color: color,
            shape: isBand ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: isBand ? BorderRadius.circular(AppRadius.chip / 2) : null,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
