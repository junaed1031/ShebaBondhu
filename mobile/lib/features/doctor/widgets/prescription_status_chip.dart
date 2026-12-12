import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

StatusChipVariant prescriptionStatusVariant(String status) {
  switch (status.trim().toLowerCase()) {
    case 'sent':
      return StatusChipVariant.warning;
    case 'confirmed':
      return StatusChipVariant.success;
    case 'declined':
    default:
      return StatusChipVariant.neutral;
  }
}

IconData prescriptionStatusIcon(String status) {
  switch (status.trim().toLowerCase()) {
    case 'sent':
      return Icons.rate_review_outlined;
    case 'confirmed':
      return Icons.check_circle_outline_rounded;
    case 'declined':
      return Icons.cancel_outlined;
    default:
      return Icons.medication_outlined;
  }
}

String prescriptionStatusLabel(String status, AppLocalizations l10n) {
  switch (status.trim().toLowerCase()) {
    case 'sent':
      return l10n.prescriptionStatusSent;
    case 'confirmed':
      return l10n.prescriptionStatusConfirmed;
    case 'declined':
      return l10n.prescriptionStatusDeclined;
    default:
      return status;
  }
}

class PrescriptionStatusChip extends StatelessWidget {
  final String status;

  const PrescriptionStatusChip({
    super.key,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    return StatusChip(
      key: Key('prescription_status_chip_${status.trim().toLowerCase()}'),
      label: prescriptionStatusLabel(status, l10n),
      variant: prescriptionStatusVariant(status),
      icon: prescriptionStatusIcon(status),
    );
  }
}
