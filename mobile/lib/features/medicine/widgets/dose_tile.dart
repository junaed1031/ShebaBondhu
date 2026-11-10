import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';

class DoseTile extends ConsumerWidget {
  final DoseLogModel dose;
  final Future<void> Function()? onTaken;

  const DoseTile({
    super.key,
    required this.dose,
    this.onTaken,
  });

  Future<void> _handleMarkTaken(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations? l10n,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    try {
      if (onTaken != null) {
        await onTaken!();
      } else {
        await ref.read(todayDosesProvider.notifier).recordDose(dose.id);
      }
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.doseMarkedTaken ?? 'Dose marked as taken',
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.doseMarkFailed ??
                'Failed to mark dose as taken. Please try again.',
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isProcessing =
        ref.watch(processingDosesProvider).contains(dose.id);

    final isTaken = dose.status.toLowerCase() == 'taken';
    final isMissed = dose.status.toLowerCase() == 'missed';
    final isTakenLate = isTaken && dose.takenLate;

    Color statusBgColor;
    Color statusTextColor;
    String statusLabel;
    IconData statusIcon;

    if (isTakenLate) {
      statusBgColor = Colors.amber.withValues(alpha: 0.2);
      statusTextColor = Colors.amber.shade900;
      statusLabel = l10n?.doseStatusTakenLate ?? 'Taken late';
      statusIcon = Icons.check_circle_outline_rounded;
    } else if (isTaken) {
      statusBgColor = Colors.green.withValues(alpha: 0.15);
      statusTextColor = Colors.green.shade800;
      statusLabel = l10n?.doseStatusTaken ?? 'Taken';
      statusIcon = Icons.check_circle_rounded;
    } else if (isMissed) {
      statusBgColor = theme.colorScheme.errorContainer.withValues(alpha: 0.4);
      statusTextColor = theme.colorScheme.error;
      statusLabel = l10n?.doseStatusMissed ?? 'Missed';
      statusIcon = Icons.error_rounded;
    } else {
      statusBgColor = Colors.orange.withValues(alpha: 0.15);
      statusTextColor = Colors.orange.shade900;
      statusLabel = l10n?.doseStatusPending ?? 'Pending';
      statusIcon = Icons.schedule_rounded;
    }

    final displayTime = formatTimeStringToDisplay(context, dose.scheduledTime);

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

    final showTakenButton = !isTaken;

    return Container(
      key: Key('dose_tile_${dose.id}'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.medication_outlined,
                  color: theme.colorScheme.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dose.medicineName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    if (doseString != null && doseString.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        doseString,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            displayTime,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: Key('dose_status_chip_${dose.id}'),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 16, color: statusTextColor),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: statusTextColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (showTakenButton) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                key: Key('dose_taken_button_${dose.id}'),
                onPressed: isProcessing
                    ? null
                    : () => _handleMarkTaken(context, ref, l10n),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      Colors.green.shade700.withValues(alpha: 0.6),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 1,
                ),
                icon: isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline_rounded, size: 22),
                label: Text(
                  l10n?.doseActionTaken ?? 'Taken',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
