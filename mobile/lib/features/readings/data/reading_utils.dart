import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

const double sugarMinMgDl = 20.0;
const double sugarMaxMgDl = 600.0;
const double sugarMinMmolL = 1.1;
const double sugarMaxMmolL = 33.3;
const double mmolToMgdlFactor = 18.0;

const int bpSystolicMin = 60;
const int bpSystolicMax = 300;
const int bpDiastolicMin = 30;
const int bpDiastolicMax = 200;

const int readingMaxFutureMinutes = 5;
const int readingMaxPastDays = 30;

enum SugarValidationError {
  empty,
  invalidNumber,
  outOfRangeMgDl,
  outOfRangeMmolL,
}

enum BpFieldValidationError {
  systolicEmpty,
  diastolicEmpty,
  notWholeNumber,
  systolicOutOfRange,
  diastolicOutOfRange,
  systolicNotGreaterThanDiastolic,
}

enum MeasuredAtValidationError {
  inFuture,
  tooOld,
}

/// Normalizes Bangla digits (০-৯) to ASCII digits (0-9).
String normalizeBanglaDigits(String input) {
  const banglaZeroCode = 0x09E6;
  const asciiZeroCode = 0x0030;
  final buffer = StringBuffer();
  for (final codeUnit in input.codeUnits) {
    if (codeUnit >= banglaZeroCode && codeUnit <= banglaZeroCode + 9) {
      buffer.writeCharCode(asciiZeroCode + (codeUnit - banglaZeroCode));
    } else {
      buffer.writeCharCode(codeUnit);
    }
  }
  return buffer.toString();
}

/// Converts ASCII digits (0-9) to Bangla digits (০-৯) when locale is Bangla.
String localizeDigits(String input, String locale) {
  if (!locale.toLowerCase().startsWith('bn')) {
    return input;
  }
  const banglaZeroCode = 0x09E6;
  const asciiZeroCode = 0x0030;
  final buffer = StringBuffer();
  for (final codeUnit in input.codeUnits) {
    if (codeUnit >= asciiZeroCode && codeUnit <= asciiZeroCode + 9) {
      buffer.writeCharCode(banglaZeroCode + (codeUnit - asciiZeroCode));
    } else {
      buffer.writeCharCode(codeUnit);
    }
  }
  return buffer.toString();
}

/// Parses a number after trimming whitespace and converting Bangla digits.
double? parseNormalizedDouble(String rawInput) {
  final normalized = normalizeBanglaDigits(rawInput).trim();
  if (normalized.isEmpty) return null;
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite) return null;
  return parsed;
}

/// Parses a whole number after trimming whitespace and converting Bangla digits.
int? parseNormalizedInt(String rawInput) {
  final normalized = normalizeBanglaDigits(rawInput).trim();
  if (normalized.isEmpty) return null;
  return int.tryParse(normalized);
}

/// Validates blood sugar input using exact backend inclusive ranges.
SugarValidationError? validateSugarInput(String rawInput, String unit) {
  final trimmed = normalizeBanglaDigits(rawInput).trim();
  if (trimmed.isEmpty) {
    return SugarValidationError.empty;
  }
  final value = double.tryParse(trimmed);
  if (value == null || !value.isFinite) {
    return SugarValidationError.invalidNumber;
  }
  if (unit == 'mmol/L') {
    if (value < sugarMinMmolL || value > sugarMaxMmolL) {
      return SugarValidationError.outOfRangeMmolL;
    }
    return null;
  }
  if (value < sugarMinMgDl || value > sugarMaxMgDl) {
    return SugarValidationError.outOfRangeMgDl;
  }
  return null;
}

/// Validates systolic blood pressure input and optional systolic > diastolic check.
BpFieldValidationError? validateSystolicInput(
  String rawSystolic, {
  String? rawDiastolic,
}) {
  final trimmed = normalizeBanglaDigits(rawSystolic).trim();
  if (trimmed.isEmpty) {
    return BpFieldValidationError.systolicEmpty;
  }
  final systolic = int.tryParse(trimmed);
  if (systolic == null) {
    return BpFieldValidationError.notWholeNumber;
  }
  if (systolic < bpSystolicMin || systolic > bpSystolicMax) {
    return BpFieldValidationError.systolicOutOfRange;
  }
  if (rawDiastolic != null) {
    final diastolic = parseNormalizedInt(rawDiastolic);
    if (diastolic != null &&
        diastolic >= bpDiastolicMin &&
        diastolic <= bpDiastolicMax &&
        systolic <= diastolic) {
      return BpFieldValidationError.systolicNotGreaterThanDiastolic;
    }
  }
  return null;
}

/// Validates diastolic blood pressure input.
BpFieldValidationError? validateDiastolicInput(String rawDiastolic) {
  final trimmed = normalizeBanglaDigits(rawDiastolic).trim();
  if (trimmed.isEmpty) {
    return BpFieldValidationError.diastolicEmpty;
  }
  final diastolic = int.tryParse(trimmed);
  if (diastolic == null) {
    return BpFieldValidationError.notWholeNumber;
  }
  if (diastolic < bpDiastolicMin || diastolic > bpDiastolicMax) {
    return BpFieldValidationError.diastolicOutOfRange;
  }
  return null;
}

/// Validates measurement timestamp against backend bounds: [now - 30d, now + 5m].
MeasuredAtValidationError? validateMeasuredAt(
  DateTime measuredAt, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  if (measuredAt.isAfter(
    reference.add(const Duration(minutes: readingMaxFutureMinutes)),
  )) {
    return MeasuredAtValidationError.inFuture;
  }
  if (measuredAt.isBefore(
    reference.subtract(const Duration(days: readingMaxPastDays)),
  )) {
    return MeasuredAtValidationError.tooOld;
  }
  return null;
}

/// Maps [SugarValidationError] to localized text.
String sugarValidationMessage(
  SugarValidationError error,
  AppLocalizations? l10n,
) {
  switch (error) {
    case SugarValidationError.empty:
      return l10n?.sugarRequired ?? 'Please enter a sugar value';
    case SugarValidationError.invalidNumber:
      return l10n?.sugarInvalidNumber ?? 'Please enter a valid number';
    case SugarValidationError.outOfRangeMgDl:
      return l10n?.sugarRangeMgDl ?? 'Enter a value between 20 and 600 mg/dL';
    case SugarValidationError.outOfRangeMmolL:
      return l10n?.sugarRangeMmolL ??
          'Enter a value between 1.1 and 33.3 mmol/L';
  }
}

/// Maps [BpFieldValidationError] to localized text.
String bpValidationMessage(
  BpFieldValidationError error,
  AppLocalizations? l10n,
) {
  switch (error) {
    case BpFieldValidationError.systolicEmpty:
      return l10n?.systolicRequired ?? 'Please enter systolic pressure';
    case BpFieldValidationError.diastolicEmpty:
      return l10n?.diastolicRequired ?? 'Please enter diastolic pressure';
    case BpFieldValidationError.notWholeNumber:
      return l10n?.bpWholeNumber ?? 'Please enter a whole number';
    case BpFieldValidationError.systolicOutOfRange:
      return l10n?.systolicRangeError ??
          'Systolic must be between 60 and 300 mmHg';
    case BpFieldValidationError.diastolicOutOfRange:
      return l10n?.diastolicRangeError ??
          'Diastolic must be between 30 and 200 mmHg';
    case BpFieldValidationError.systolicNotGreaterThanDiastolic:
      return l10n?.systolicGreaterThanDiastolic ??
          'Systolic must be greater than diastolic';
  }
}

/// Maps [MeasuredAtValidationError] to localized text.
String measuredAtValidationMessage(
  MeasuredAtValidationError error,
  AppLocalizations? l10n,
) {
  switch (error) {
    case MeasuredAtValidationError.inFuture:
      return l10n?.measuredAtFutureError ??
          'Measurement time cannot be in the future';
    case MeasuredAtValidationError.tooOld:
      return l10n?.measuredAtTooOldError ??
          'Measurement time cannot be older than 30 days';
  }
}

/// Converts blood sugar values between 'mg/dL' and 'mmol/L' (1 mmol/L = 18 mg/dL).
double convertSugarValue(double value, String fromUnit, String toUnit) {
  if (fromUnit == toUnit) return value;
  if (fromUnit == 'mmol/L' && toUnit == 'mg/dL') {
    return value * mmolToMgdlFactor;
  }
  if (fromUnit == 'mg/dL' && toUnit == 'mmol/L') {
    return value / mmolToMgdlFactor;
  }
  return value;
}

/// Formats a numeric reading using intl and localizes digits for Bangla.
String formatReadingNumber(
  num value, {
  required String locale,
  int maxDecimals = 1,
  bool forceDecimal = false,
}) {
  final pattern = forceDecimal ? '0.0' : (maxDecimals <= 0 ? '0' : '0.#');
  final formatted = NumberFormat(pattern, locale).format(value);
  return localizeDigits(formatted, locale);
}

/// Formats a sugar reading value in its display locale.
String formatSugarValue(
  double value,
  String unit, {
  required String locale,
}) {
  if (unit == 'mg/dL') {
    final isWhole = value == value.roundToDouble();
    return formatReadingNumber(
      value,
      locale: locale,
      maxDecimals: isWhole ? 0 : 1,
    );
  }
  return formatReadingNumber(value, locale: locale, maxDecimals: 1);
}

/// Formats systolic/diastolic blood pressure in the active locale.
String formatBpValue(
  int systolic,
  int diastolic, {
  required String locale,
}) {
  final sys = formatReadingNumber(systolic, locale: locale, maxDecimals: 0);
  final dia = formatReadingNumber(diastolic, locale: locale, maxDecimals: 0);
  return '$sys/$dia';
}

/// Parses an ISO 8601 timestamp into Asia/Dhaka (+06:00) wall-clock DateTime.
DateTime? parseReadingMeasuredAtDhaka(String? iso) {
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

/// Formats a local DateTime as ISO 8601 with its timezone offset.
String formatMeasuredAtIso(DateTime localDt) {
  final y = localDt.year.toString().padLeft(4, '0');
  final m = localDt.month.toString().padLeft(2, '0');
  final d = localDt.day.toString().padLeft(2, '0');
  final hh = localDt.hour.toString().padLeft(2, '0');
  final mm = localDt.minute.toString().padLeft(2, '0');
  final ss = localDt.second.toString().padLeft(2, '0');
  final offsetMinutes = localDt.timeZoneOffset.inMinutes;
  final sign = offsetMinutes >= 0 ? '+' : '-';
  final absMinutes = offsetMinutes.abs();
  final offH = (absMinutes ~/ 60).toString().padLeft(2, '0');
  final offM = (absMinutes % 60).toString().padLeft(2, '0');
  return '$y-$m-${d}T$hh:$mm:$ss$sign$offH:$offM';
}

/// Formats a date using intl in the active locale with localized digits.
String formatReadingDate(DateTime dt, {required String locale}) {
  return localizeDigits(DateFormat.yMMMd(locale).format(dt), locale);
}

/// Formats a short month+day date (for chart axis labels).
String formatReadingShortDate(DateTime dt, {required String locale}) {
  return localizeDigits(DateFormat.MMMd(locale).format(dt), locale);
}

/// Formats time of day using intl in the active locale with localized digits.
String formatReadingTime(DateTime dt, {required String locale}) {
  return localizeDigits(DateFormat.jm(locale).format(dt), locale);
}

/// Formats an ISO timestamp into localized date + time.
String formatReadingDateTime(String iso, {required String locale}) {
  final dt = parseReadingMeasuredAtDhaka(iso);
  if (dt == null) return '';
  return '${formatReadingDate(dt, locale: locale)}, '
      '${formatReadingTime(dt, locale: locale)}';
}

/// Groups readings by Asia/Dhaka calendar day, newest day & newest reading first.
List<ReadingDayGroup> groupReadingsByDay(List<ReadingModel> readings) {
  if (readings.isEmpty) return const [];

  final parsedItems = <(DateTime dt, ReadingModel reading)>[];
  for (final reading in readings) {
    final dt =
        parseReadingMeasuredAtDhaka(reading.measuredAt) ?? DateTime(1970, 1, 1);
    parsedItems.add((dt, reading));
  }

  parsedItems.sort((a, b) {
    final cmp = b.$1.compareTo(a.$1);
    if (cmp != 0) return cmp;
    return b.$2.createdAt.compareTo(a.$2.createdAt);
  });

  final grouped = <String, List<ReadingModel>>{};
  final groupDates = <String, DateTime>{};

  for (final item in parsedItems) {
    final dt = item.$1;
    final key = '${dt.year.toString().padLeft(4, '0')}-'
        '${dt.month.toString().padLeft(2, '0')}-'
        '${dt.day.toString().padLeft(2, '0')}';
    grouped.putIfAbsent(key, () => <ReadingModel>[]).add(item.$2);
    groupDates.putIfAbsent(key, () => DateTime(dt.year, dt.month, dt.day));
  }

  return grouped.entries
      .map(
        (entry) => ReadingDayGroup(
          dateKey: entry.key,
          date: groupDates[entry.key]!,
          readings: entry.value,
        ),
      )
      .toList();
}
