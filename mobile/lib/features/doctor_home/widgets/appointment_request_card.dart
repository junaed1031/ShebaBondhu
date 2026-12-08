import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/widgets/appointment_status_chip.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';

class AppointmentRequestCard extends StatelessWidget {
  final AppointmentModel appointment;
  final bool showActions;
  final bool isBusy;
  final VoidCallback? onTap;
  final VoidCallback? onConfirm;
  final VoidCallback? onReject;

  const AppointmentRequestCard({
    super.key,
    required this.appointment,
    this.showActions = true,
    this.isBusy = false,
    this.onTap,
    this.onConfirm,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    final patientDisplayName = (appointment.patientName ?? '').trim().isNotEmpty
        ? appointment.patientName!.trim()
        : l10n.doctorPatientNameUnknown;
    final demographics = formatPatientDemographics(
      age: appointment.patientAge,
      gender: appointment.patientGender,
      l10n: l10n,
      locale: locale,
    );
    final scheduledFormatted =
        formatScheduledDateTime(appointment.scheduledAt, locale: locale);
    final preferredDateFormatted =
        formatAppointmentDate(appointment.preferredDate, locale: locale);
    final preferredTimeFormatted = formatPreferredTimeLabel(
      appointment.preferredTime,
      l10n: l10n,
      locale: locale,
    );
    final dateTimeLine = scheduledFormatted != null &&
            (appointment.status == 'confirmed' ||
                appointment.status == 'completed')
        ? scheduledFormatted
        : '$preferredDateFormatted • $preferredTimeFormatted';

    final summaryShared = appointment.allowSummary;
    final summaryLabel = summaryShared
        ? l10n.doctorSummarySharedLabel
        : l10n.doctorSummaryNotSharedLabel;

    return AppCard(
      key: Key('doctor_appointment_card_${appointment.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      patientDisplayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (demographics.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        demographics,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppointmentStatusChip(status: appointment.status),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.notes_rounded,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  appointment.reason,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Icon(
                Icons.event_outlined,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  dateTimeLine,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            key: Key('request_card_summary_status_${appointment.id}'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: summaryShared
                  ? appColors.infoContainer
                  : colorScheme.surfaceContainerHighest,
              borderRadius: AppRadius.chipBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  summaryShared
                      ? Icons.description_outlined
                      : Icons.visibility_off_outlined,
                  size: 16,
                  color: summaryShared
                      ? appColors.onInfoContainer
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    summaryLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: summaryShared
                          ? appColors.onInfoContainer
                          : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showActions && appointment.isRequest) ...[
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      key: Key('request_card_reject_${appointment.id}'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colorScheme.error,
                        side: BorderSide(color: colorScheme.error),
                      ),
                      onPressed: isBusy ? null : onReject,
                      icon: const Icon(Icons.close_rounded),
                      label: Text(l10n.doctorRejectButton),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      key: Key('request_card_confirm_${appointment.id}'),
                      onPressed: isBusy ? null : onConfirm,
                      icon: isBusy
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(l10n.doctorConfirmButton),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
