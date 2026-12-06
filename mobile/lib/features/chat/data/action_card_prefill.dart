import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

final RegExp _itemIndexPrefixRe = RegExp(r'^#\s*[0-9০-৯]+\s+');
final RegExp _parentheticalTagRe = RegExp(r'\([^)]*\)');
final RegExp _time12Re = RegExp(
  r'\b(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)\b',
  caseSensitive: false,
);
final RegExp _time24StandaloneRe = RegExp(
  r'(?<![0-9:\-/])(\d{1,2}):(\d{2})(?!\s*(?:a\.?m\.?|p\.?m\.?|\d))',
  caseSensitive: false,
);
final RegExp _isoDateRe = RegExp(r'\b(\d{4}-\d{2}-\d{2})\b');
final RegExp _bpSlashRe = RegExp(r'(\d{2,3})\s*/\s*(\d{2,3})');
final RegExp _numberRe = RegExp(r'\d+(?:\.\d+)?');

String _normalizeCardLabel(String raw) {
  return raw.trim().replaceFirst(_itemIndexPrefixRe, '').trim().toLowerCase();
}

bool _isNotSpecifiedValue(String raw) {
  final normalized = raw.trim().toLowerCase();
  return normalized.isEmpty ||
      normalized == 'not specified' ||
      normalized == 'উল্লেখ করা হয়নি' ||
      normalized == 'উল্লেখ করা হয়নি';
}

/// Ensures any 24-hour "HH:MM" time tokens inside a confirmation card field
/// value are displayed in 12-hour AM/PM format in [locale], preserving any
/// tags like `(suggested)` or `(প্রস্তাবিত)`.
String formatCardFieldValueForDisplay(
  String label,
  String value, {
  required String locale,
}) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return value;

  final normalizedAscii = normalizeBanglaDigits(trimmed);
  if (!_time24StandaloneRe.hasMatch(normalizedAscii)) {
    return value;
  }

  // Only convert values that look like time/datetime fields or contain HH:MM
  // without AM/PM (skip ISO dates without times, etc., already excluded by regex).
  final buffer = StringBuffer();
  var lastEnd = 0;
  for (final match in _time24StandaloneRe.allMatches(normalizedAscii)) {
    final hour = int.tryParse(match.group(1) ?? '');
    final minute = int.tryParse(match.group(2) ?? '');
    if (hour == null || minute == null || hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      continue;
    }
    if (match.start > lastEnd) {
      buffer.write(trimmed.substring(lastEnd, match.start));
    }
    final formatted12h = formatTime(
      TimeOfDay(hour: hour, minute: minute),
      locale: locale,
    );
    buffer.write(formatted12h);
    lastEnd = match.end;
  }
  if (lastEnd == 0) {
    return value;
  }
  if (lastEnd < trimmed.length) {
    buffer.write(trimmed.substring(lastEnd));
  }
  return buffer.toString();
}

/// Parses comma-separated 12-hour or 24-hour times from a card's Times field
/// into sorted, deduplicated 24-hour `'HH:MM'` storage strings.
List<String> parseCardTimesTo24Hour(String raw) {
  if (_isNotSpecifiedValue(raw)) return const [];
  final parts = raw.split(',');
  final seen = <String>{};
  final result = <String>[];

  for (final part in parts) {
    final cleaned = normalizeBanglaDigits(
      part.replaceAll(_parentheticalTagRe, ''),
    ).trim();
    if (cleaned.isEmpty) continue;

    String? hhmm;
    final m12 = _time12Re.firstMatch(cleaned);
    if (m12 != null) {
      final hour12 = int.tryParse(m12.group(1) ?? '');
      final minute = int.tryParse(m12.group(2) ?? '0') ?? 0;
      final period = (m12.group(3) ?? '').replaceAll('.', '').toLowerCase();
      if (hour12 != null &&
          hour12 >= 1 &&
          hour12 <= 12 &&
          minute >= 0 &&
          minute <= 59) {
        final hour24 = period == 'am'
            ? (hour12 == 12 ? 0 : hour12)
            : (hour12 == 12 ? 12 : hour12 + 12);
        hhmm =
            '${hour24.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
      }
    } else {
      final m24 = _time24StandaloneRe.firstMatch(cleaned);
      if (m24 != null) {
        final hour = int.tryParse(m24.group(1) ?? '');
        final minute = int.tryParse(m24.group(2) ?? '');
        if (hour != null &&
            hour >= 0 &&
            hour <= 23 &&
            minute != null &&
            minute >= 0 &&
            minute <= 59) {
          hhmm =
              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        }
      }
    }

    if (hhmm != null && seen.add(hhmm)) {
      result.add(hhmm);
    }
  }

  result.sort();
  return result;
}

String _deriveFrequencyFromTimesCount(int count) {
  switch (count) {
    case 1:
      return 'once';
    case 2:
      return 'twice';
    case 3:
      return 'thrice';
    default:
      return 'custom';
  }
}

/// Extracts prefill fields for [AddMedicineScreen] from a pending medicine
/// confirmation card (supports both EN and BN labels and first item of batches).
MedicineFormPrefill parseMedicinePrefillFromCard(PendingActionModel action) {
  final valuesByKey = <String, String>{};
  for (final field in action.fields) {
    final normLabel = _normalizeCardLabel(field.label);
    String? key;
    if (normLabel == 'name' || normLabel == 'নাম') {
      key = 'name';
    } else if (normLabel == 'dose' || normLabel == 'ডোজ') {
      key = 'dose';
    } else if (normLabel == 'times' ||
        normLabel == 'time' ||
        normLabel == 'সময়' ||
        normLabel == 'সময়') {
      key = 'times';
    } else if (normLabel == 'instructions' || normLabel == 'নির্দেশনা') {
      key = 'instructions';
    } else if (normLabel == 'start/end date' ||
        normLabel == 'dates' ||
        normLabel == 'date' ||
        normLabel == 'শুরু/শেষ তারিখ') {
      key = 'dates';
    }
    if (key != null && !valuesByKey.containsKey(key)) {
      valuesByKey[key] = field.value.trim();
    }
  }

  final rawName = valuesByKey['name'];
  final name = (rawName != null && !_isNotSpecifiedValue(rawName))
      ? rawName
      : null;

  final rawDose = valuesByKey['dose'];
  final dose = (rawDose != null && !_isNotSpecifiedValue(rawDose))
      ? rawDose
      : null;

  final rawTimes = valuesByKey['times'];
  final times =
      rawTimes != null ? parseCardTimesTo24Hour(rawTimes) : const <String>[];

  final rawInstructions = valuesByKey['instructions'];
  final instructions =
      (rawInstructions != null && !_isNotSpecifiedValue(rawInstructions))
          ? rawInstructions
          : null;

  String? startDate;
  String? endDate;
  final rawDates = valuesByKey['dates'];
  if (rawDates != null && !_isNotSpecifiedValue(rawDates)) {
    final normalizedDates = normalizeBanglaDigits(rawDates);
    final matches =
        _isoDateRe.allMatches(normalizedDates).map((m) => m.group(1)!).toList();
    if (matches.length >= 2) {
      startDate = matches[0];
      endDate = matches[1];
    } else if (matches.length == 1) {
      final lower = normalizedDates.toLowerCase();
      if (lower.contains('until') || lower.contains('শেষ')) {
        endDate = matches[0];
      } else {
        startDate = matches[0];
      }
    }
  }

  return MedicineFormPrefill(
    name: name,
    dose: dose,
    frequency:
        times.isNotEmpty ? _deriveFrequencyFromTimesCount(times.length) : null,
    times: times,
    instructions: instructions,
    startDate: startDate,
    endDate: endDate,
  );
}

/// Finds the existing active medicine matching [prefill.name] and merges any
/// non-empty fields from [prefill] for editing via `update_medicine`.
MedicineModel? mergeMedicineUpdatePrefill(
  MedicineFormPrefill prefill,
  List<MedicineModel> activeMedicines,
) {
  final targetName = prefill.name?.trim().toLowerCase();
  if (targetName == null || targetName.isEmpty || activeMedicines.isEmpty) {
    return null;
  }

  MedicineModel? matched;
  for (final med in activeMedicines) {
    if (med.name.trim().toLowerCase() == targetName) {
      matched = med;
      break;
    }
  }

  if (matched == null) {
    final partialMatches = activeMedicines.where((med) {
      final medLower = med.name.trim().toLowerCase();
      return medLower.contains(targetName) || targetName.contains(medLower);
    }).toList();
    if (partialMatches.length == 1) {
      matched = partialMatches.first;
    }
  }

  if (matched == null) return null;

  final updatedTimes =
      prefill.times.isNotEmpty ? prefill.times : matched.times;
  final updatedFrequency = prefill.times.isNotEmpty
      ? _deriveFrequencyFromTimesCount(prefill.times.length)
      : matched.frequency;

  return matched.copyWith(
    name: prefill.name ?? matched.name,
    dose: prefill.dose ?? matched.dose,
    frequency: updatedFrequency,
    times: updatedTimes,
    instructions: prefill.instructions ?? matched.instructions,
    startDate: prefill.startDate ?? matched.startDate,
    endDate: prefill.endDate ?? matched.endDate,
  );
}

DateTime? _parseCardMeasuredAt(String raw) {
  if (_isNotSpecifiedValue(raw)) return null;
  final ascii = normalizeBanglaDigits(raw).trim();
  final directIso = DateTime.tryParse(ascii);
  if (directIso != null) {
    return directIso.isUtc ? directIso.toLocal() : directIso;
  }

  final dateMatch = _isoDateRe.firstMatch(ascii);
  if (dateMatch == null) return null;
  final datePart = DateTime.tryParse(dateMatch.group(1)!);
  if (datePart == null) return null;

  final times = parseCardTimesTo24Hour(ascii.substring(dateMatch.end));
  if (times.isEmpty) {
    return DateTime(datePart.year, datePart.month, datePart.day);
  }
  final tod = storageStringToTimeOfDay(times.first);
  return DateTime(
    datePart.year,
    datePart.month,
    datePart.day,
    tod.hour,
    tod.minute,
  );
}

/// Extracts prefill fields for [AddReadingScreen] from a pending
/// `record_reading` confirmation card (supports EN and BN labels/values).
ReadingFormPrefill parseReadingPrefillFromCard(PendingActionModel action) {
  final valuesByKey = <String, String>{};
  for (final field in action.fields) {
    final normLabel = _normalizeCardLabel(field.label);
    String? key;
    if (normLabel == 'type' || normLabel == 'ধরন') {
      key = 'type';
    } else if (normLabel == 'value' ||
        normLabel == 'reading' ||
        normLabel == 'মান') {
      key = 'value';
    } else if (normLabel == 'context' || normLabel == 'অবস্থা') {
      key = 'context';
    } else if (normLabel == 'measured at' ||
        normLabel == 'পরিমাপের সময়' ||
        normLabel == 'পরিমাপের সময়') {
      key = 'measured_at';
    } else if (normLabel == 'notes' || normLabel == 'নোট') {
      key = 'notes';
    }
    if (key != null && !valuesByKey.containsKey(key)) {
      valuesByKey[key] = field.value.trim();
    }
  }

  final rawType = (valuesByKey['type'] ?? '').toLowerCase();
  final rawValue = valuesByKey['value'] ?? '';
  final asciiValue = normalizeBanglaDigits(rawValue);

  var type = (rawType.contains('bp') ||
          rawType.contains('pressure') ||
          rawType.contains('রক্তচাপ'))
      ? 'bp'
      : 'sugar';

  final bpMatch = _bpSlashRe.firstMatch(asciiValue);
  if (bpMatch != null) {
    type = 'bp';
  }

  String? sugarValue;
  String? sugarUnit;
  String? systolic;
  String? diastolic;

  if (type == 'bp') {
    if (bpMatch != null) {
      systolic = bpMatch.group(1);
      diastolic = bpMatch.group(2);
    }
  } else {
    final numMatch = _numberRe.firstMatch(asciiValue);
    if (numMatch != null) {
      sugarValue = numMatch.group(0);
    }
    final lowerVal = asciiValue.toLowerCase();
    if (lowerVal.contains('mmol')) {
      sugarUnit = 'mmol/L';
    } else if (lowerVal.contains('mg')) {
      sugarUnit = 'mg/dL';
    }
  }

  String? context;
  final rawContext = (valuesByKey['context'] ?? '').trim().toLowerCase();
  if (rawContext == 'fasting' || rawContext == 'খালি পেটে') {
    context = 'fasting';
  } else if (rawContext == 'after meal' ||
      rawContext == 'after_meal' ||
      rawContext == 'খাওয়ার পরে' ||
      rawContext == 'খাওয়ার পরে') {
    context = 'after_meal';
  } else if (rawContext == 'random' ||
      rawContext == 'যেকোনো সময়' ||
      rawContext == 'যেকোনো সময়') {
    context = 'random';
  }

  final measuredAt = valuesByKey['measured_at'] != null
      ? _parseCardMeasuredAt(valuesByKey['measured_at']!)
      : null;

  final rawNotes = valuesByKey['notes'];
  final notes = (rawNotes != null && !_isNotSpecifiedValue(rawNotes))
      ? rawNotes
      : null;

  return ReadingFormPrefill(
    type: type,
    sugarValue: sugarValue,
    sugarUnit: sugarUnit,
    context: context,
    systolic: systolic,
    diastolic: diastolic,
    measuredAt: measuredAt,
    notes: notes,
  );
}
