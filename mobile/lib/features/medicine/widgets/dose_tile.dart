import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/taken_time_sheet.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class DoseTile extends ConsumerWidget {
  final DoseLogModel dose;
  final Future<void> Function(String? takenAt)? onTaken;
  final TakenTimePicker? timePicker;
  final EdgeInsetsGeometry? margin;

  const DoseTile({
    super.key,
    required this.dose,
    this.onTaken,
    this.timePicker,
    this.margin,
  });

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
    final now = ref.watch(doseClockProvider)();

    final buttonState = resolveDoseButtonState(dose, now: now);
    final isTaken = buttonState == DoseButtonState.taken;
    final canUndo = canUndoDose(dose);

    final chipKind = resolveDoseChipKind(
      status: dose.status,
      isLate: dose.isLate,
      takenAt: dose.takenAt,
      recordedAt: dose.recordedAt,
      recordedAfterAlert: dose.recordedAfterAlert,
    );
    final statusLabel = formatDoseChipText(
      l10n: l10n,
      status: dose.status,
      isLate: dose.isLate,
      takenAt: dose.takenAt,
      recordedAt: dose.recordedAt,
      recordedAfterAlert: dose.recordedAfterAlert,
    );

    final (StatusChipVariant variant, IconData statusIcon) = switch (chipKind) {
      DoseDisplayChipKind.takenLate => (
          StatusChipVariant.warning,
          Icons.check_circle_outline_rounded,
        ),
      DoseDisplayChipKind.taken ||
      DoseDisplayChipKind.takenRecordedLater => (
          StatusChipVariant.success,
          Icons.check_circle_rounded,
        ),
      DoseDisplayChipKind.missed => (
          StatusChipVariant.danger,
          Icons.error_outline_rounded,
        ),
      DoseDisplayChipKind.pending => (
          StatusChipVariant.info,
          Icons.schedule_rounded,
        ),
    };

    final displayTime = localizeDigits(
      formatTimeStringToDisplay(context, dose.scheduledTime),
      l10n.localeName,
    );

    final availableFromDt = resolveDoseAvailableFrom(dose);
    final availableFromDisplay = availableFromDt != null
        ? formatDoseClockTime(availableFromDt, locale: l10n.localeName)
        : displayTime;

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

    final tileContent = Container(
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
              if (canUndo) ...[
                const SizedBox(width: AppSpacing.xs),
                PopupMenuButton<String>(
                  key: Key('dose_menu_button_${dose.id}'),
                  tooltip: l10n.doseMoreActionsTooltip,
                  enabled: !isProcessing,
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  iconSize: 22,
                  onSelected: (value) {
                    if (value == 'undo') {
                      handleDoseUndoWithConfirmation(
                        context: context,
                        ref: ref,
                        dose: dose,
                      );
                    }
                  },
                  itemBuilder: (menuContext) => [
                    PopupMenuItem<String>(
                      key: Key('dose_undo_menu_item_${dose.id}'),
                      value: 'undo',
                      height: 48,
                      child: Row(
                        children: [
                          Icon(
                            Icons.undo_rounded,
                            size: 20,
                            color: appColors.danger,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            l10n.doseMarkAsNotTaken,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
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
                onPressed: isProcessing ||
                        buttonState == DoseButtonState.tooEarly
                    ? null
                    : () => handleDoseTakenFlow(
                          context: context,
                          ref: ref,
                          dose: dose,
                          customOnTaken: onTaken,
                          timePicker: timePicker,
                        ),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  backgroundColor: appColors.success,
                  foregroundColor: appColors.onSuccess,
                  disabledBackgroundColor: buttonState == DoseButtonState.tooEarly
                      ? colorScheme.surfaceContainerHighest
                      : appColors.success.withValues(alpha: 0.6),
                  disabledForegroundColor:
                      buttonState == DoseButtonState.tooEarly
                          ? colorScheme.onSurfaceVariant
                          : appColors.onSuccess,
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
                          Icon(
                            buttonState == DoseButtonState.tooEarly
                                ? Icons.schedule_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 22,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(
                            child: Text(
                              buttonState == DoseButtonState.tooEarly
                                  ? l10n.doseAvailableFrom(availableFromDisplay)
                                  : l10n.doseActionTaken,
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

    return Padding(
      key: Key('dose_tile_${dose.id}'),
      padding: margin ?? const EdgeInsets.only(bottom: AppSpacing.md),
      child: canUndo && !isProcessing
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: AppRadius.buttonBorder,
                onLongPress: () => handleDoseUndoWithConfirmation(
                  context: context,
                  ref: ref,
                  dose: dose,
                ),
                child: tileContent,
              ),
            )
          : tileContent,
    );
  }
}
