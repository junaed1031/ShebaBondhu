import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

enum AppointmentRequestValidationError {
  missingDate,
  dateInPast,
  dateTooFar,
  emptyReason,
  reasonTooLong,
}

String formatAppointmentDate(
  String yyyyMmDd, {
  required String locale,
}) {
  final parsed = DateTime.tryParse(yyyyMmDd.trim());
  if (parsed == null) return localizeDigits(yyyyMmDd, locale);
  final effectiveLocale = locale.trim().isEmpty ? 'en' : locale.trim();
  final formatted = DateFormat.yMMMd(effectiveLocale).format(parsed);
  return localizeDigits(
    formatted.replaceAll('\u202F', ' ').replaceAll('\u00A0', ' '),
    effectiveLocale,
  );
}

String formatPreferredTimeLabel(
  String? preferredTime, {
  required AppLocalizations l10n,
  required String locale,
}) {
  final cleaned = preferredTime?.trim();
  if (cleaned == null || cleaned.isEmpty) {
    return l10n.appointmentTimeNotSpecified;
  }
  switch (cleaned.toLowerCase()) {
    case 'morning':
      return l10n.appointmentTimeMorning;
    case 'afternoon':
      return l10n.appointmentTimeAfternoon;
    case 'evening':
      return l10n.appointmentTimeEvening;
    default:
      if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(cleaned)) {
        return formatStorageTime(cleaned, locale: locale);
      }
      return cleaned;
  }
}

String? formatScheduledDateTime(
  String? iso, {
  required String locale,
}) {
  final raw = iso?.trim();
  if (raw == null || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  final dhaka = parsed.isUtc
      ? parsed.add(const Duration(hours: 6))
      : parsed;
  final wall = DateTime(
    dhaka.year,
    dhaka.month,
    dhaka.day,
    dhaka.hour,
    dhaka.minute,
    dhaka.second,
  );
  return formatDateTime(wall, locale: locale);
}

String? formatScheduledClockTime(
  String? iso, {
  required String locale,
}) {
  final raw = iso?.trim();
  if (raw == null || raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  final dhaka = parsed.isUtc
      ? parsed.add(const Duration(hours: 6))
      : parsed;
  final wall = DateTime(
    dhaka.year,
    dhaka.month,
    dhaka.day,
    dhaka.hour,
    dhaka.minute,
    dhaka.second,
  );
  return formatTime(wall, locale: locale);
}

List<AppointmentRequestValidationError> validateAppointmentRequestForm({
  required DateTime? preferredDate,
  required String reason,
  required DateTime todayDhaka,
}) {
  final errors = <AppointmentRequestValidationError>[];
  final todayOnly = DateTime(todayDhaka.year, todayDhaka.month, todayDhaka.day);
  final maxDate = todayOnly.add(const Duration(days: kMaxAppointmentAdvanceDays));

  if (preferredDate == null) {
    errors.add(AppointmentRequestValidationError.missingDate);
  } else {
    final pickedOnly = DateTime(
      preferredDate.year,
      preferredDate.month,
      preferredDate.day,
    );
    if (pickedOnly.isBefore(todayOnly)) {
      errors.add(AppointmentRequestValidationError.dateInPast);
    } else if (pickedOnly.isAfter(maxDate)) {
      errors.add(AppointmentRequestValidationError.dateTooFar);
    }
  }

  final trimmedReason = reason.trim();
  if (trimmedReason.isEmpty) {
    errors.add(AppointmentRequestValidationError.emptyReason);
  } else if (trimmedReason.length > kMaxAppointmentReasonLength) {
    errors.add(AppointmentRequestValidationError.reasonTooLong);
  }

  return errors;
}
