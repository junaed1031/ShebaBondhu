import 'package:flutter/material.dart';

/// Formats [TimeOfDay] into 24-hour "HH:mm" string.
String formatTimeOfDayTo24Hour(TimeOfDay time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Parses a 24-hour "HH:mm" string into [TimeOfDay].
TimeOfDay parseTimeString(String hhmm) {
  final parts = hhmm.split(':');
  final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0;
  final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return TimeOfDay(hour: hour, minute: minute);
}

/// Formats a 24-hour "HH:mm" string into localized or 12-hour AM/PM string.
String formatTimeStringToDisplay(BuildContext context, String hhmm) {
  final time = parseTimeString(hhmm);
  return time.format(context);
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

