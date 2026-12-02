import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/adherence_chart.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class AdherenceScreen extends ConsumerWidget {
  const AdherenceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final locale = l10n.localeName;
    final adherenceAsync = ref.watch(weeklyAdherenceProvider);
    final adherence = adherenceAsync.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.weeklyAdherenceTitle),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(weeklyAdherenceProvider.notifier).refresh(),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (adherence != null && adherence.days.isNotEmpty) ...[
                      _buildSummaryCard(
                        context: context,
                        l10n: l10n,
                        theme: theme,
                        colorScheme: colorScheme,
                        appColors: appColors,
                        locale: locale,
                        avgPct: adherence.averagePct,
                        daysCount: adherence.days.length,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    const AdherenceChart(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard({
    required BuildContext context,
    required AppLocalizations l10n,
    required ThemeData theme,
    required ColorScheme colorScheme,
    required AppColors appColors,
    required String locale,
    required double? avgPct,
    required int daysCount,
  }) {
    final (
      Color statusColor,
      StatusChipVariant variant,
      String statusLabel,
      IconData statusIcon,
    ) = avgPct == null
        ? (
            colorScheme.primary,
            StatusChipVariant.neutral,
            l10n.adherenceStatusModerate,
            Icons.insights_rounded,
          )
        : avgPct >= 80
            ? (
                appColors.success,
                StatusChipVariant.success,
                l10n.adherenceStatusGood,
                Icons.check_circle_rounded,
              )
            : avgPct >= 50
                ? (
                    appColors.warning,
                    StatusChipVariant.warning,
                    l10n.adherenceStatusModerate,
                    Icons.schedule_rounded,
                  )
                : (
                    appColors.danger,
                    StatusChipVariant.danger,
                    l10n.adherenceStatusPoor,
                    Icons.error_outline_rounded,
                  );

    final bigPctText = avgPct != null
        ? localizeDigits('${avgPct.round()}%', locale)
        : '--';
    final progressValue = ((avgPct ?? 0) / 100).clamp(0.0, 1.0);

    return AppCard(
      key: const Key('adherence_summary_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.weeklyAdherenceOverall,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                fit: FlexFit.loose,
                child: StatusChip(
                  label: statusLabel,
                  variant: variant,
                  icon: statusIcon,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            bigPctText,
            style: theme.textTheme.displayLarge?.copyWith(
              color: statusColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: AppRadius.chipBorder,
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: AppSpacing.sm,
              backgroundColor: colorScheme.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.adherenceLast7DaysSub,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.adherenceDaysTracked(
              localizeDigits('$daysCount', locale),
            ),
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
