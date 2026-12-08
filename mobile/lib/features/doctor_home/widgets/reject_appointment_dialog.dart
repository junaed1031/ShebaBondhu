import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';

class RejectOrCancelAppointmentDialog extends StatefulWidget {
  final String title;
  final String message;
  final String reasonLabel;
  final String reasonHint;
  final String confirmLabel;
  final String cancelLabel;
  final Key reasonFieldKey;
  final Key confirmButtonKey;
  final Key cancelButtonKey;
  final bool isDanger;

  const RejectOrCancelAppointmentDialog({
    super.key,
    required this.title,
    required this.message,
    required this.reasonLabel,
    required this.reasonHint,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.reasonFieldKey,
    required this.confirmButtonKey,
    required this.cancelButtonKey,
    this.isDanger = true,
  });

  factory RejectOrCancelAppointmentDialog.reject(AppLocalizations l10n) {
    return RejectOrCancelAppointmentDialog(
      title: l10n.doctorRejectDialogTitle,
      message: l10n.doctorRejectDialogMessage,
      reasonLabel: l10n.doctorRejectReasonLabel,
      reasonHint: l10n.doctorRejectReasonHint,
      confirmLabel: l10n.doctorRejectConfirmButton,
      cancelLabel: l10n.cancel,
      reasonFieldKey: const Key('reject_appointment_reason_field'),
      confirmButtonKey: const Key('reject_appointment_confirm_button'),
      cancelButtonKey: const Key('reject_appointment_cancel_button'),
    );
  }

  factory RejectOrCancelAppointmentDialog.cancel(AppLocalizations l10n) {
    return RejectOrCancelAppointmentDialog(
      title: l10n.doctorCancelDialogTitle,
      message: l10n.doctorCancelDialogMessage,
      reasonLabel: l10n.appointmentCancelReasonLabel,
      reasonHint: l10n.appointmentCancelReasonHint,
      confirmLabel: l10n.appointmentCancelConfirmButton,
      cancelLabel: l10n.appointmentCancelKeepButton,
      reasonFieldKey: const Key('doctor_cancel_reason_field'),
      confirmButtonKey: const Key('doctor_cancel_confirm_button'),
      cancelButtonKey: const Key('doctor_cancel_keep_button'),
    );
  }

  @override
  State<RejectOrCancelAppointmentDialog> createState() =>
      _RejectOrCancelAppointmentDialogState();
}

class _RejectOrCancelAppointmentDialogState
    extends State<RejectOrCancelAppointmentDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AlertDialog(
      title: Text(
        widget.title,
        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message, style: theme.textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: widget.reasonFieldKey,
            controller: _reasonController,
            maxLength: kMaxAppointmentReasonLength,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: widget.reasonLabel,
              hintText: widget.reasonHint,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: widget.cancelButtonKey,
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          key: widget.confirmButtonKey,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: widget.isDanger ? colorScheme.error : null,
            foregroundColor: widget.isDanger ? colorScheme.onError : null,
          ),
          onPressed: () => Navigator.of(context).pop(_reasonController.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
