import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';

/// Formats [TimeOfDay] into 24-hour "HH:mm" string.
String formatTimeOfDayTo24Hour(TimeOfDay time) {
  return timeOfDayToStorageString(time);
}

/// Parses a 24-hour "HH:mm" string into [TimeOfDay].
TimeOfDay parseTimeString(String hhmm) {
  return storageStringToTimeOfDay(hhmm);
}

/// Formats a 24-hour "HH:mm" string into localized 12-hour AM/PM string.
String formatTimeStringToDisplay(BuildContext context, String hhmm) {
  final locale = Localizations.maybeLocaleOf(context)?.languageCode ?? 'bn';
  return formatStorageTime(hhmm, locale: locale);
}

/// Formats a [DateTime] into "YYYY-MM-DD" string.
String formatDateToString(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Parses a "YYYY-MM-DD" string into [DateTime].
DateTime? parseDateString(String? str) {
  if (str == null || str.trim().isEmpty) return null;
  return DateTime.tryParse(str.trim());
}

