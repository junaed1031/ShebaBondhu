import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';

class DoseTile extends StatelessWidget {
  final DoseLogModel dose;

  const DoseTile({
    super.key,
    required this.dose,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    Color statusBgColor;
    Color statusTextColor;
    String statusLabel;
    IconData statusIcon;

    switch (dose.status.toLowerCase()) {
      case 'taken':
        statusBgColor = Colors.green.withValues(alpha: 0.15);
        statusTextColor = Colors.green.shade800;
        statusLabel = l10n?.doseStatusTaken ?? 'Taken';
        statusIcon = Icons.check_circle_rounded;
        break;
      case 'missed':
        statusBgColor = theme.colorScheme.errorContainer.withValues(alpha: 0.4);
        statusTextColor = theme.colorScheme.error;
        statusLabel = l10n?.doseStatusMissed ?? 'Missed';
        statusIcon = Icons.error_rounded;
        break;
      case 'pending':
      default:
        statusBgColor = Colors.orange.withValues(alpha: 0.15);
        statusTextColor = Colors.orange.shade900;
        statusLabel = l10n?.doseStatusPending ?? 'Pending';
        statusIcon = Icons.schedule_rounded;
        break;
    }

    final displayTime = formatTimeStringToDisplay(context, dose.scheduledTime);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.access_time_rounded,
              color: theme.colorScheme.primary,
              size: 24,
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
                const SizedBox(height: 4),
                Text(
                  displayTime,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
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
    );
  }
}

