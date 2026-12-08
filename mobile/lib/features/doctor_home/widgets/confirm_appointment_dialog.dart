import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

class ConfirmAppointmentDialog extends StatefulWidget {
  final AppointmentModel appointment;
  final DateTime Function()? nowProvider;

  const ConfirmAppointmentDialog({
    super.key,
    required this.appointment,
    this.nowProvider,
  });

  @override
  State<ConfirmAppointmentDialog> createState() =>
      _ConfirmAppointmentDialogState();
}

class _ConfirmAppointmentDialogState extends State<ConfirmAppointmentDialog> {
  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  bool _showPastError = false;

  DateTime _now() => (widget.nowProvider ?? nowDhakaWallClock)();

  @override
  void initState() {
    super.initState();
    final now = _now();
    final initial = defaultConfirmDateTime(widget.appointment, now);
    _selectedDate = DateTime(initial.year, initial.month, initial.day);
    _selectedTime = TimeOfDay(hour: initial.hour, minute: initial.minute);
    _showPastError = !isScheduledTimeInFuture(_combinedDateTime(), now);
  }

  DateTime _combinedDateTime() {
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );
  }

  Future<void> _pickDate() async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _selectedDate.isBefore(today) ? today : _selectedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
      _showPastError = !isScheduledTimeInFuture(_combinedDateTime(), _now());
    });
  }

  Future<void> _pickTime() async {
    final picked = await showAppTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedTime = picked;
      _showPastError = !isScheduledTimeInFuture(_combinedDateTime(), _now());
    });
  }

  void _submit() {
    final candidate = _combinedDateTime();
    final now = _now();
    if (!isScheduledTimeInFuture(candidate, now)) {
      setState(() {
        _showPastError = true;
      });
      return;
    }
    Navigator.of(context).pop(formatDhakaIsoDateTime(candidate));
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final formattedDate = localizeDigits(
      DateFormat.yMMMd(locale.isEmpty ? 'en' : locale)
          .format(_selectedDate)
          .replaceAll('\u202F', ' ')
          .replaceAll('\u00A0', ' '),
      locale,
    );
    final formattedTime = formatTime(_selectedTime, locale: locale);

    return AlertDialog(
      title: Text(
        l10n.doctorConfirmDialogTitle,
        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if ((widget.appointment.patientName ?? '').isNotEmpty) ...[
              Text(
                widget.appointment.patientName!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            InkWell(
              key: const Key('confirm_appointment_date_picker'),
              onTap: _pickDate,
              borderRadius: AppRadius.buttonBorder,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.doctorConfirmDialogDateLabel,
                  prefixIcon: const Icon(Icons.calendar_today_outlined),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formattedDate,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            InkWell(
              key: const Key('confirm_appointment_time_picker'),
              onTap: _pickTime,
              borderRadius: AppRadius.buttonBorder,
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l10n.doctorConfirmDialogTimeLabel,
                  prefixIcon: const Icon(Icons.access_time_rounded),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 32),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formattedTime,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_showPastError) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                key: const Key('confirm_appointment_past_time_error'),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: AppRadius.buttonBorder,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: colorScheme.onErrorContainer,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.doctorConfirmDialogPastTimeError,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('confirm_appointment_cancel_button'),
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          key: const Key('confirm_appointment_submit_button'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _submit,
          child: Text(l10n.doctorConfirmDialogSubmitButton),
        ),
      ],
    );
  }
}
