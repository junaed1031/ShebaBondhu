import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

const Duration largeRecordingGapThreshold = Duration(minutes: 30);

enum DoseButtonState { tooEarly, available, taken }

enum TakenTimeChoice { justNow, scheduledTime, anotherTime }

enum DoseDisplayChipKind {
  taken,
  takenLate,
  takenRecordedLater,
  missed,
  pending,
}

/// Returns the current wall-clock time in Asia/Dhaka (+06:00).
DateTime nowDhakaWallClock() {
  final dhaka = DateTime.now().toUtc().add(const Duration(hours: 6));
  return DateTime(
    dhaka.year,
    dhaka.month,
    dhaka.day,
    dhaka.hour,
    dhaka.minute,
    dhaka.second,
  );
}

/// Parses an ISO 8601 timestamp into an Asia/Dhaka (+06:00) wall-clock DateTime.
DateTime? parseDoseTimestamp(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(iso.trim());
  if (parsed == null) return null;
  if (parsed.isUtc) {
    final dhaka = parsed.add(const Duration(hours: 6));
    return DateTime(
      dhaka.year,
      dhaka.month,
      dhaka.day,
      dhaka.hour,
      dhaka.minute,
      dhaka.second,
    );
  }
  return DateTime(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
  );
}

/// Formats an Asia/Dhaka wall-clock DateTime as an ISO 8601 string with +06:00.
String formatDoseIsoTimestamp(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y-$m-${d}T$hh:$mm:$ss+06:00';
}

/// Formats a DateTime's clock time (e.g. "8:05 AM" in English, localized in Bangla).
String formatDoseClockTime(DateTime dt, {required String locale}) {
  final isBangla = locale.toLowerCase().startsWith('bn');
  final raw = isBangla
      ? DateFormat.jm(locale).format(dt)
      : DateFormat('h:mm a', 'en').format(dt);
  final normalized = raw.replaceAll('\u202F', ' ').replaceAll('\u00A0', ' ');
  return localizeDigits(normalized, locale);
}

/// Formats an "HH:mm" string as a clock time (e.g. "8:00 AM" in English).
String formatDoseScheduleTime(String hhmm, {required String locale}) {
  final parts = hhmm.split(':');
  final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
  final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return formatDoseClockTime(
    DateTime(2000, 1, 1, hour.clamp(0, 23), minute.clamp(0, 59)),
    locale: locale,
  );
}

/// Resolves the scheduled DateTime (Asia/Dhaka wall-clock) for a dose log.
DateTime? resolveDoseScheduledDateTime(
  DoseLogModel dose, {
  DateTime? referenceNow,
}) {
  final fromScheduledAt = parseDoseTimestamp(dose.scheduledAt);
  if (fromScheduledAt != null) return fromScheduledAt;

  final parts = dose.scheduledTime.split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;

  DateTime? baseDate;
  if (dose.scheduledDate != null && dose.scheduledDate!.trim().isNotEmpty) {
    baseDate = DateTime.tryParse(dose.scheduledDate!.trim());
  }
  baseDate ??= parseDoseTimestamp(dose.availableFrom);
  baseDate ??= referenceNow;
  if (baseDate == null) return null;

  return DateTime(
    baseDate.year,
    baseDate.month,
    baseDate.day,
    hour.clamp(0, 23),
    minute.clamp(0, 59),
  );
}

/// Resolves the earliest allowed DateTime for taking a dose.
DateTime? resolveDoseAvailableFrom(DoseLogModel dose) {
  return parseDoseTimestamp(dose.availableFrom);
}

/// Determines the button state for a dose relative to [now].
DoseButtonState resolveDoseButtonState(
  DoseLogModel dose, {
  required DateTime now,
}) {
  if (dose.status.toLowerCase() == 'taken') {
    return DoseButtonState.taken;
  }
  final availableFrom = resolveDoseAvailableFrom(dose);
  if (availableFrom != null && now.isBefore(availableFrom)) {
    return DoseButtonState.tooEarly;
  }
  return DoseButtonState.available;
}

/// Returns true if a taken dose is eligible for undo.
bool canUndoDose(DoseLogModel dose) {
  return dose.status.toLowerCase() == 'taken' && dose.canUndo;
}

/// Returns true when the dose was recorded noticeably after being taken or after a missed alert.
bool isDoseRecordedLater({
  String? takenAt,
  String? recordedAt,
  bool recordedAfterAlert = false,
}) {
  if (recordedAfterAlert) return true;
  final takenDt = parseDoseTimestamp(takenAt);
  final recordedDt = parseDoseTimestamp(recordedAt);
  if (takenDt == null || recordedDt == null) return false;
  return recordedDt.difference(takenDt) >= largeRecordingGapThreshold;
}

/// Resolves the v2 display chip kind for both patient and guardian dose rows.
DoseDisplayChipKind resolveDoseChipKind({
  required String status,
  required bool isLate,
  String? takenAt,
  String? recordedAt,
  bool recordedAfterAlert = false,
}) {
  final normalized = status.toLowerCase();
  if (normalized == 'taken') {
    if (isLate) {
      return DoseDisplayChipKind.takenLate;
    }
    if (isDoseRecordedLater(
      takenAt: takenAt,
      recordedAt: recordedAt,
      recordedAfterAlert: recordedAfterAlert,
    )) {
      return DoseDisplayChipKind.takenRecordedLater;
    }
    return DoseDisplayChipKind.taken;
  }
  if (normalized == 'missed') {
    return DoseDisplayChipKind.missed;
  }
  return DoseDisplayChipKind.pending;
}

/// Formats the v2 dose status chip label in the active locale.
String formatDoseChipText({
  required AppLocalizations l10n,
  required String status,
  required bool isLate,
  String? takenAt,
  String? recordedAt,
  bool recordedAfterAlert = false,
}) {
  final kind = resolveDoseChipKind(
    status: status,
    isLate: isLate,
    takenAt: takenAt,
    recordedAt: recordedAt,
    recordedAfterAlert: recordedAfterAlert,
  );
  final locale = l10n.localeName;
  final takenDt = parseDoseTimestamp(takenAt);
  final formattedTakenTime =
      takenDt != null ? formatDoseClockTime(takenDt, locale: locale) : null;

  switch (kind) {
    case DoseDisplayChipKind.taken:
      return formattedTakenTime != null
          ? l10n.doseChipTakenAt(formattedTakenTime)
          : l10n.doseStatusTaken;
    case DoseDisplayChipKind.takenLate:
      return formattedTakenTime != null
          ? l10n.doseChipTakenLateAt(formattedTakenTime)
          : l10n.doseStatusTakenLate;
    case DoseDisplayChipKind.takenRecordedLater:
      return formattedTakenTime != null
          ? l10n.doseChipTakenRecordedLater(formattedTakenTime)
          : l10n.doseStatusTaken;
    case DoseDisplayChipKind.missed:
      return l10n.doseStatusMissed;
    case DoseDisplayChipKind.pending:
      return l10n.doseStatusPending;
  }
}

/// Returns the localized "Recorded at <time>" label for guardian recorded-later doses, or null.
String? formatDoseRecordedAtLabel({
  required AppLocalizations l10n,
  required String status,
  required bool isLate,
  String? takenAt,
  String? recordedAt,
  bool recordedAfterAlert = false,
}) {
  final kind = resolveDoseChipKind(
    status: status,
    isLate: isLate,
    takenAt: takenAt,
    recordedAt: recordedAt,
    recordedAfterAlert: recordedAfterAlert,
  );
  if (kind != DoseDisplayChipKind.takenRecordedLater) return null;
  final recordedDt = parseDoseTimestamp(recordedAt);
  if (recordedDt == null) return null;
  final timeText = formatDoseClockTime(recordedDt, locale: l10n.localeName);
  return l10n.doseRecordedAt(timeText);
}

/// Maps a TakenTimeChoice to the concrete Asia/Dhaka DateTime to send as taken_at.
DateTime resolveTakenDateTimeForChoice({
  required TakenTimeChoice choice,
  required DoseLogModel dose,
  required DateTime now,
  TimeOfDay? customTime,
}) {
  switch (choice) {
    case TakenTimeChoice.justNow:
      return now;
    case TakenTimeChoice.scheduledTime:
      return resolveDoseScheduledDateTime(dose, referenceNow: now) ?? now;
    case TakenTimeChoice.anotherTime:
      final base =
          resolveDoseScheduledDateTime(dose, referenceNow: now) ?? now;
      final picked =
          customTime ?? TimeOfDay(hour: now.hour, minute: now.minute);
      return DateTime(
        base.year,
        base.month,
        base.day,
        picked.hour,
        picked.minute,
      );
  }
}

/// Validates a custom taken_at candidate against [earliestAllowed, now].
/// Compares at minute granularity so selecting the current minute is allowed.
String? validateCustomTakenTime({
  required DateTime candidate,
  required DateTime? earliestAllowed,
  required DateTime now,
  required AppLocalizations l10n,
}) {
  final candidateMinute = DateTime(
    candidate.year,
    candidate.month,
    candidate.day,
    candidate.hour,
    candidate.minute,
  );
  if (earliestAllowed != null) {
    final earliestMinute = DateTime(
      earliestAllowed.year,
      earliestAllowed.month,
      earliestAllowed.day,
      earliestAllowed.hour,
      earliestAllowed.minute,
    );
    if (candidateMinute.isBefore(earliestMinute)) {
      return l10n.doseTakenTimeBeforeAllowed(
        formatDoseClockTime(earliestAllowed, locale: l10n.localeName),
      );
    }
  }
  final nowMinute = DateTime(
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
  );
  if (candidateMinute.isAfter(nowMinute)) {
    return l10n.doseTakenTimeInFuture;
  }
  return null;
}
