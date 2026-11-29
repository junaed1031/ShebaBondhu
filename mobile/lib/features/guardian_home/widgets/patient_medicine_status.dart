import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

/// Shared adherence status chip used on Guardian Home and Patient Dashboard.
class GuardianAdherenceStatusChip extends StatelessWidget {
  final AdherenceChipKind kind;
  final Key? chipKey;

  const GuardianAdherenceStatusChip({
    super.key,
    required this.kind,
    this.chipKey,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final Color bgColor;
    final Color fgColor;
    final IconData icon;
    final String label;

    switch (kind) {
      case AdherenceChipKind.green:
        bgColor = Colors.green.shade50;
        fgColor = Colors.green.shade800;
        icon = Icons.check_circle_rounded;
        label = l10n?.guardianStatusGreen ?? 'All taken / nothing due';
        break;
      case AdherenceChipKind.yellow:
        bgColor = Colors.amber.shade50;
        fgColor = Colors.amber.shade900;
        icon = Icons.schedule_rounded;
        label = l10n?.guardianStatusYellow ?? 'A dose is late';
        break;
      case AdherenceChipKind.red:
        bgColor = Colors.red.shade50;
        fgColor = Colors.red.shade800;
        icon = Icons.error_rounded;
        label = l10n?.guardianStatusRed ?? 'Missed';
        break;
    }

    return Container(
      key: chipKey,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fgColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fgColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: fgColor,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Top summary card showing today's adherence color, percentage, and dose counts.
class PatientMedicineStatusCard extends StatelessWidget {
  final GuardianTodayStatusModel today;

  const PatientMedicineStatusCard({
    super.key,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final chipKind = mapAdherenceStatusToChip(today.adherenceStatus);

    final Color borderColor;
    final Color tintColor;
    switch (chipKind) {
      case AdherenceChipKind.green:
        borderColor = Colors.green.shade300;
        tintColor = Colors.green.shade50.withValues(alpha: 0.55);
        break;
      case AdherenceChipKind.yellow:
        borderColor = Colors.amber.shade400;
        tintColor = Colors.amber.shade50.withValues(alpha: 0.65);
        break;
      case AdherenceChipKind.red:
        borderColor = Colors.red.shade300;
        tintColor = Colors.red.shade50.withValues(alpha: 0.55);
        break;
    }

    final pctStr = today.adherencePct != null
        ? localizeDigits(today.adherencePct.toString(), locale)
        : null;

    return Container(
      key: const Key('guardian_top_status_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tintColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.medication_rounded,
                color: theme.colorScheme.onSurface,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n?.todaysMedicineStatusTitle ?? "Today's Medicine Status",
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GuardianAdherenceStatusChip(
                kind: chipKind,
                chipKey: const Key('guardian_dashboard_status_chip'),
              ),
              if (pctStr != null)
                Text(
                  l10n?.adherencePctLabel(pctStr) ?? '$pctStr% adherence',
                  key: const Key('guardian_adherence_pct_text'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_taken_count_box'),
                  label: l10n?.countTakenLabel ?? 'Taken',
                  count: localizeDigits(today.takenDoses.toString(), locale),
                  accentColor: Colors.green.shade800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_missed_count_box'),
                  label: l10n?.countMissedLabel ?? 'Missed',
                  count: localizeDigits(today.missedDoses.toString(), locale),
                  accentColor: Colors.red.shade700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_pending_count_box'),
                  label: l10n?.countPendingLabel ?? 'Pending',
                  count: localizeDigits(today.pendingDoses.toString(), locale),
                  accentColor: Colors.orange.shade900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  final Key boxKey;
  final String label;
  final String count;
  final Color accentColor;

  const _CountBox({
    required this.boxKey,
    required this.label,
    required this.count,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: boxKey,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          Text(
            count,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: accentColor,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Read-only list of today's scheduled doses with status chips.
class PatientTodayDosesCard extends StatelessWidget {
  final List<GuardianDoseItemModel> doses;

  const PatientTodayDosesCard({
    super.key,
    required this.doses,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Container(
      key: const Key('guardian_today_doses_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                  Icons.schedule_rounded,
                  color: theme.colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n?.todaysMedicinesTitle ?? "Today's Medicines",
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (doses.isEmpty)
            Container(
              key: const Key('guardian_doses_empty_state'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: Text(
                l10n?.noDosesToday ?? 'No medicines scheduled for today',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 16,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < doses.length; i++)
                  _ReadOnlyDoseRow(
                    dose: doses[i],
                    index: i,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReadOnlyDoseRow extends StatelessWidget {
  final GuardianDoseItemModel dose;
  final int index;

  const _ReadOnlyDoseRow({
    required this.dose,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';

    final chipKind = mapDoseStatusToChip(
      status: dose.status,
      takenLate: dose.takenLate,
    );

    final Color bgColor;
    final Color textColor;
    final String label;
    final IconData icon;

    switch (chipKind) {
      case DoseChipKind.takenLate:
        bgColor = Colors.amber.withValues(alpha: 0.2);
        textColor = Colors.amber.shade900;
        label = l10n?.doseStatusTakenLate ?? 'Taken late';
        icon = Icons.check_circle_outline_rounded;
        break;
      case DoseChipKind.taken:
        bgColor = Colors.green.withValues(alpha: 0.15);
        textColor = Colors.green.shade800;
        label = l10n?.doseStatusTaken ?? 'Taken';
        icon = Icons.check_circle_rounded;
        break;
      case DoseChipKind.missed:
        bgColor = theme.colorScheme.errorContainer.withValues(alpha: 0.45);
        textColor = theme.colorScheme.error;
        label = l10n?.doseStatusMissed ?? 'Missed';
        icon = Icons.error_rounded;
        break;
      case DoseChipKind.pending:
        bgColor = Colors.orange.withValues(alpha: 0.15);
        textColor = Colors.orange.shade900;
        label = l10n?.doseStatusPending ?? 'Pending';
        icon = Icons.schedule_rounded;
        break;
    }

    final displayTime = localizeDigits(
      formatTimeStringToDisplay(context, dose.scheduledTime),
      locale,
    );

    return Container(
      key: Key('guardian_dose_row_$index'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.medicineName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                if (dose.dose.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    dose.dose,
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
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            key: Key('guardian_dose_chip_$index'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: textColor),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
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
