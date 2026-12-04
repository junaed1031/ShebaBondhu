import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class DoseTile extends ConsumerWidget {
  final DoseLogModel dose;
  final Future<void> Function()? onTaken;
  final EdgeInsetsGeometry? margin;

  const DoseTile({
    super.key,
    required this.dose,
    this.onTaken,
    this.margin,
  });

  Future<void> _handleMarkTaken(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);
    try {
      if (onTaken != null) {
        await onTaken!();
      } else {
        await ref.read(todayDosesProvider.notifier).recordDose(dose.id);
      }
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.doseMarkedTaken),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (_) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.doseMarkFailed,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: appColors.onDanger,
            ),
          ),
          backgroundColor: appColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isProcessing =
        ref.watch(processingDosesProvider).contains(dose.id);

    final statusLower = dose.status.toLowerCase();
    final isTaken = statusLower == 'taken';
    final isMissed = statusLower == 'missed';
    final isTakenLate = isTaken && dose.takenLate;

    final (StatusChipVariant variant, String statusLabel, IconData statusIcon) =
        isTakenLate
            ? (
                StatusChipVariant.warning,
                l10n.doseStatusTakenLate,
                Icons.check_circle_outline_rounded,
              )
            : isTaken
                ? (
                    StatusChipVariant.success,
                    l10n.doseStatusTaken,
                    Icons.check_circle_rounded,
                  )
                : isMissed
                    ? (
                        StatusChipVariant.danger,
                        l10n.doseStatusMissed,
                        Icons.error_outline_rounded,
                      )
                    : (
                        StatusChipVariant.info,
                        l10n.doseStatusPending,
                        Icons.schedule_rounded,
                      );

    final displayTime = localizeDigits(
      formatTimeStringToDisplay(context, dose.scheduledTime),
      l10n.localeName,
    );

    // Determine dose amount
    String? doseString = dose.dose;
    if (doseString == null || doseString.isEmpty) {
      final medicines = ref.watch(medicineListProvider).value;
      if (medicines != null) {
        for (final m in medicines) {
          if (m.id == dose.medicineId) {
            doseString = m.dose;
            break;
          }
        }
      }
    }

    return Container(
      key: Key('dose_tile_${dose.id}'),
      margin: margin ?? const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.buttonBorder,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.6 : 0.85,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 20,
                      color: isTaken
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.primary,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        displayTime,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isTaken
                              ? colorScheme.onSurfaceVariant
                              : colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                fit: FlexFit.loose,
                child: StatusChip(
                  key: Key('dose_status_chip_${dose.id}'),
                  label: statusLabel,
                  variant: variant,
                  icon: statusIcon,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            dose.medicineName,
            style: theme.textTheme.titleMedium,
          ),
          if (doseString != null && doseString.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              doseString,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (!isTaken) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: Key('dose_taken_button_${dose.id}'),
                onPressed: isProcessing
                    ? null
                    : () => _handleMarkTaken(context, ref, l10n),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: appColors.success,
                  foregroundColor: appColors.onSuccess,
                  disabledBackgroundColor:
                      appColors.success.withValues(alpha: 0.6),
                  disabledForegroundColor: appColors.onSuccess,
                ),
                child: isProcessing
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: appColors.onSuccess,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Text(
                              l10n.doseActionTaken,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
