import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

StatusChipVariant appointmentStatusVariant(String status) {
  switch (status.trim().toLowerCase()) {
    case 'requested':
      return StatusChipVariant.warning;
    case 'confirmed':
      return StatusChipVariant.success;
    case 'completed':
      return StatusChipVariant.info;
    case 'rejected':
      return StatusChipVariant.danger;
    case 'cancelled':
    case 'expired':
    default:
      return StatusChipVariant.neutral;
  }
}

IconData appointmentStatusIcon(String status) {
  switch (status.trim().toLowerCase()) {
    case 'requested':
      return Icons.schedule_rounded;
    case 'confirmed':
      return Icons.check_circle_outline_rounded;
    case 'completed':
      return Icons.task_alt_rounded;
    case 'rejected':
      return Icons.cancel_outlined;
    case 'cancelled':
      return Icons.block_rounded;
    case 'expired':
      return Icons.timer_off_outlined;
    default:
      return Icons.info_outline_rounded;
  }
}

String appointmentStatusLabel(String status, AppLocalizations l10n) {
  switch (status.trim().toLowerCase()) {
    case 'requested':
      return l10n.appointmentStatusRequested;
    case 'confirmed':
      return l10n.appointmentStatusConfirmed;
    case 'completed':
      return l10n.appointmentStatusCompleted;
    case 'cancelled':
      return l10n.appointmentStatusCancelled;
    case 'rejected':
      return l10n.appointmentStatusRejected;
    case 'expired':
      return l10n.appointmentStatusExpired;
    default:
      return status;
  }
}

class AppointmentStatusChip extends StatelessWidget {
  final String status;

  const AppointmentStatusChip({
    super.key,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    return StatusChip(
      key: Key('appointment_status_chip_${status.trim().toLowerCase()}'),
      label: appointmentStatusLabel(status, l10n),
      variant: appointmentStatusVariant(status),
      icon: appointmentStatusIcon(status),
    );
  }
}
