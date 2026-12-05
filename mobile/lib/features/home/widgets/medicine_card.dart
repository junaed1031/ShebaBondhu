import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/dose_tile.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class TodayMedicinesCard extends ConsumerWidget {
  const TodayMedicinesCard({super.key});

  void _openMedicines(BuildContext context) {
    try {
      context.go('/medicines');
    } catch (_) {
      try {
        context.push('/medicines');
      } catch (_) {}
    }
  }

  void _openAddMedicine(BuildContext context) {
    try {
      context.push('/medicine/add');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final locale = l10n.localeName;
    final todayDosesAsync = ref.watch(todayDosesProvider);

    return Column(
      key: const Key('today_medicines_card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.todaysMedicinesTitle,
          icon: Icons.medication_outlined,
          trailing: TextButton(
            key: const Key('todays_medicines_view_all_button'),
            onPressed: () => _openMedicines(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    l10n.viewAllMedicines,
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
        AppCard(
          child: todayDosesAsync.when(
            loading: () => LoadingView(
              key: const Key('todays_medicines_loading'),
              message: l10n.todaysMedicinesLoading,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            ),
            error: (err, stack) => ErrorStateView(
              key: const Key('todays_medicines_error'),
              message: l10n.todaysMedicinesError,
              retryButtonKey: const Key('todays_medicines_retry_button'),
              onRetry: () => ref.read(todayDosesProvider.notifier).refresh(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            ),
            data: (todayDoses) {
              final doses = todayDoses.doses;

              if (doses.isEmpty) {
                return EmptyStateView(
                  key: const Key('todays_medicines_empty'),
                  icon: Icons.medication_outlined,
                  title: l10n.noDosesToday,
                  message: l10n.noMedicinesDesc,
                  actionLabel: l10n.addMedicine,
                  actionIcon: Icons.add_rounded,
                  actionButtonKey: const Key('todays_medicines_add_button'),
                  onAction: () => _openAddMedicine(context),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                );
              }

              final summary = todayDoses.summary;
              final progress = summary.total > 0
                  ? (summary.taken / summary.total).clamp(0.0, 1.0)
                  : 0.0;
              final Color progressColor;
              if (summary.total > 0 && summary.taken >= summary.total) {
                progressColor = appColors.success;
              } else if (summary.missed > 0) {
                progressColor = appColors.warning;
              } else {
                progressColor = colorScheme.primary;
              }

              final summaryText = l10n.dosesSummary(
                summary.taken,
                summary.total,
              );
              final pctText = localizeDigits(
                '${(progress * 100).round()}%',
                locale,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          summaryText,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        pctText,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: progressColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ClipRRect(
                    borderRadius: AppRadius.chipBorder,
                    child: LinearProgressIndicator(
                      key: const Key('todays_medicines_progress_bar'),
                      value: progress,
                      minHeight: AppSpacing.sm,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                      valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  for (int i = 0; i < doses.length; i++) ...[
                    DoseTile(
                      dose: doses[i],
                      margin: EdgeInsets.zero,
                    ),
                    if (i < doses.length - 1)
                      const SizedBox(height: AppSpacing.md),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
