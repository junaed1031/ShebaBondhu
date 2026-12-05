import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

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

    final StatusChipVariant variant;
    final IconData icon;
    final String label;

    switch (kind) {
      case AdherenceChipKind.green:
        variant = StatusChipVariant.success;
        icon = Icons.check_circle_rounded;
        label = l10n?.guardianStatusGreen ?? 'All taken / nothing due';
        break;
      case AdherenceChipKind.yellow:
        variant = StatusChipVariant.warning;
        icon = Icons.schedule_rounded;
        label = l10n?.guardianStatusYellow ?? 'A dose is late';
        break;
      case AdherenceChipKind.red:
        variant = StatusChipVariant.danger;
        icon = Icons.error_rounded;
        label = l10n?.guardianStatusRed ?? 'Missed';
        break;
    }

    return StatusChip(
      key: chipKey,
      label: label,
      variant: variant,
      icon: icon,
    );
  }
}

/// Top summary card showing today's adherence percentage and dose counts.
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
    final appColors = context.appColors;
    final locale = l10n?.localeName ?? 'bn';
    final chipKind = mapAdherenceStatusToChip(today.adherenceStatus);

    final Color statusColor;
    switch (chipKind) {
      case AdherenceChipKind.green:
        statusColor = appColors.success;
        break;
      case AdherenceChipKind.yellow:
        statusColor = appColors.warning;
        break;
      case AdherenceChipKind.red:
        statusColor = appColors.danger;
        break;
    }

    final pctStr = today.adherencePct != null
        ? localizeDigits(today.adherencePct.toString(), locale)
        : null;

    return AppCard(
      key: const Key('guardian_top_status_card'),
      borderColor: statusColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pctStr != null) ...[
            Text(
              l10n?.adherencePctLabel(pctStr) ?? '$pctStr% adherence',
              key: const Key('guardian_adherence_pct_text'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          Row(
            children: [
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_taken_count_box'),
                  label: l10n?.countTakenLabel ?? 'Taken',
                  count: localizeDigits(today.takenDoses.toString(), locale),
                  accentColor: appColors.success,
                  containerColor: appColors.successContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_missed_count_box'),
                  label: l10n?.countMissedLabel ?? 'Missed',
                  count: localizeDigits(today.missedDoses.toString(), locale),
                  accentColor: appColors.danger,
                  containerColor: appColors.dangerContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _CountBox(
                  boxKey: const Key('guardian_pending_count_box'),
                  label: l10n?.countPendingLabel ?? 'Pending',
                  count: localizeDigits(today.pendingDoses.toString(), locale),
                  accentColor: appColors.warning,
                  containerColor: appColors.warningContainer,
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
  final Color containerColor;

  const _CountBox({
    required this.boxKey,
    required this.label,
    required this.count,
    required this.accentColor,
    required this.containerColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: boxKey,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: containerColor.withValues(alpha: 0.45),
        borderRadius: AppRadius.buttonBorder,
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          Text(
            count,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: accentColor,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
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

    return Column(
      key: const Key('guardian_today_doses_card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n?.todaysMedicinesTitle ?? "Today's Medicines",
          icon: Icons.schedule_rounded,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          child: doses.isEmpty
              ? EmptyStateView(
                  key: const Key('guardian_doses_empty_state'),
                  icon: Icons.medication_outlined,
                  title: l10n?.noDosesToday ?? 'No medicines scheduled for today',
                )
              : Column(
                  children: [
                    for (int i = 0; i < doses.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      _ReadOnlyDoseRow(
                        dose: doses[i],
                        index: i,
                      ),
                    ],
                  ],
                ),
        ),
      ],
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
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final locale = l10n.localeName;

    final chipKind = resolveDoseChipKind(
      status: dose.status,
      isLate: dose.isLate,
      takenAt: dose.takenAt,
      recordedAt: dose.recordedAt,
      recordedAfterAlert: dose.recordedAfterAlert,
    );
    final label = formatDoseChipText(
      l10n: l10n,
      status: dose.status,
      isLate: dose.isLate,
      takenAt: dose.takenAt,
      recordedAt: dose.recordedAt,
      recordedAfterAlert: dose.recordedAfterAlert,
    );
    final recordedAtLabel = formatDoseRecordedAtLabel(
      l10n: l10n,
      status: dose.status,
      isLate: dose.isLate,
      takenAt: dose.takenAt,
      recordedAt: dose.recordedAt,
      recordedAfterAlert: dose.recordedAfterAlert,
    );

    final (StatusChipVariant variant, IconData icon) = switch (chipKind) {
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
          Icons.error_rounded,
        ),
      DoseDisplayChipKind.pending => (
          StatusChipVariant.neutral,
          Icons.schedule_rounded,
        ),
    };

    final displayTime = localizeDigits(
      formatTimeStringToDisplay(context, dose.scheduledTime),
      locale,
    );

    return Container(
      key: Key('guardian_dose_row_$index'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: AppRadius.buttonBorder,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dose.medicineName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (dose.dose.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        dose.dose,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time_rounded,
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            displayTime,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                fit: FlexFit.loose,
                child: StatusChip(
                  key: Key('guardian_dose_chip_$index'),
                  label: label,
                  variant: variant,
                  icon: icon,
                ),
              ),
            ],
          ),
          if (recordedAtLabel != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              recordedAtLabel,
              key: Key('guardian_dose_recorded_at_$index'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
