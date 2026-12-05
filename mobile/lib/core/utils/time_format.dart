import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

String _normalizeLocale(String locale) {
  final trimmed = locale.trim();
  if (trimmed.isEmpty) return 'en';
  return trimmed;
}

String _normalizeIntlSpaces(String input) {
  return input.replaceAll('\u202F', ' ').replaceAll('\u00A0', ' ');
}

/// Converts ASCII digits (0-9) to Bangla digits (০-৯) when [locale] is Bangla.
String localizeTimeDigits(String input, String locale) {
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

/// Converts a [TimeOfDay] into a 24-hour "HH:MM" storage string.
String timeOfDayToStorageString(TimeOfDay time) {
  final hour = time.hour.clamp(0, 23).toString().padLeft(2, '0');
  final minute = time.minute.clamp(0, 59).toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// Parses a 24-hour "HH:MM" storage string into a [TimeOfDay].
TimeOfDay storageStringToTimeOfDay(String hhmm) {
  final parts = hhmm.trim().split(':');
  final hour = (parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0).clamp(0, 23);
  final minute =
      (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0).clamp(0, 59);
  return TimeOfDay(hour: hour, minute: minute);
}

DateTime _toDateTime(Object time) {
  if (time is DateTime) return time;
  if (time is TimeOfDay) {
    return DateTime(2000, 1, 1, time.hour, time.minute);
  }
  throw ArgumentError.value(
    time,
    'time',
    'Expected a TimeOfDay or DateTime.',
  );
}

/// Formats a [TimeOfDay] or [DateTime] in 12-hour AM/PM format using [intl]
/// for [locale], normalizing narrow spaces and localizing digits for Bangla.
String formatTime(Object time, {required String locale}) {
  final dt = _toDateTime(time);
  final effectiveLocale = _normalizeLocale(locale);
  final raw = DateFormat.jm(effectiveLocale).format(dt);
  return localizeTimeDigits(_normalizeIntlSpaces(raw), effectiveLocale);
}

/// Formats a 24-hour "HH:MM" storage string into localized 12-hour AM/PM text.
String formatStorageTime(String hhmm, {required String locale}) {
  return formatTime(storageStringToTimeOfDay(hhmm), locale: locale);
}

/// Formats a [DateTime] into localized date + 12-hour AM/PM time.
String formatDateTime(DateTime dt, {required String locale}) {
  final effectiveLocale = _normalizeLocale(locale);
  final datePart = localizeTimeDigits(
    _normalizeIntlSpaces(DateFormat.yMMMd(effectiveLocale).format(dt)),
    effectiveLocale,
  );
  final timePart = formatTime(dt, locale: effectiveLocale);
  return '$datePart, $timePart';
}

class _TwelveHourMaterialLocalizationBn extends MaterialLocalizationBn {
  const _TwelveHourMaterialLocalizationBn({
    super.localeName = 'bn',
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  @override
  TimeOfDayFormat get timeOfDayFormatRaw => TimeOfDayFormat.h_colon_mm_space_a;
}

class _TwelveHourBnMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _TwelveHourBnMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'bn';

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    final localeName = Intl.canonicalizedLocale(locale.toString());
    final dateLocale = DateFormat.localeExists(localeName)
        ? localeName
        : (DateFormat.localeExists(locale.languageCode)
            ? locale.languageCode
            : 'bn');
    final numberLocale = NumberFormat.localeExists(localeName)
        ? localeName
        : (NumberFormat.localeExists(locale.languageCode)
            ? locale.languageCode
            : 'bn');
    return SynchronousFuture<MaterialLocalizations>(
      _TwelveHourMaterialLocalizationBn(
        localeName: localeName,
        fullYearFormat: DateFormat.y(dateLocale),
        compactDateFormat: DateFormat.yMd(dateLocale),
        shortDateFormat: DateFormat.yMMMd(dateLocale),
        mediumDateFormat: DateFormat.MMMEd(dateLocale),
        longDateFormat: DateFormat.yMMMMEEEEd(dateLocale),
        yearMonthFormat: DateFormat.yMMMM(dateLocale),
        shortMonthDayFormat: DateFormat.MMMd(dateLocale),
        decimalFormat: NumberFormat.decimalPattern(numberLocale),
        twoDigitZeroPaddedFormat: NumberFormat('00', numberLocale),
      ),
    );
  }

  @override
  bool shouldReload(_TwelveHourBnMaterialLocalizationsDelegate old) => false;
}

/// Wraps [showTimePicker] forcing 12-hour (1-12 + AM/PM) mode regardless of
/// the device's 24-hour clock setting.
Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  TimePickerEntryMode initialEntryMode = TimePickerEntryMode.dial,
  String? cancelText,
  String? confirmText,
  String? helpText,
  String? errorInvalidText,
  String? hourLabelText,
  String? minuteLabelText,
  RouteSettings? routeSettings,
  EntryModeChangeCallback? onEntryModeChanged,
  Offset? anchorPoint,
  Orientation? orientation,
  TransitionBuilder? builder,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    initialEntryMode: initialEntryMode,
    cancelText: cancelText,
    confirmText: confirmText,
    helpText: helpText,
    errorInvalidText: errorInvalidText,
    hourLabelText: hourLabelText,
    minuteLabelText: minuteLabelText,
    routeSettings: routeSettings,
    onEntryModeChanged: onEntryModeChanged,
    anchorPoint: anchorPoint,
    orientation: orientation,
    builder: (dialogContext, child) {
      Widget wrapped = MediaQuery(
        data: MediaQuery.of(dialogContext).copyWith(alwaysUse24HourFormat: false),
        child: child ?? const SizedBox.shrink(),
      );
      if (Localizations.maybeLocaleOf(dialogContext)?.languageCode == 'bn') {
        wrapped = Localizations.override(
          context: dialogContext,
          delegates: const <LocalizationsDelegate<dynamic>>[
            _TwelveHourBnMaterialLocalizationsDelegate(),
          ],
          child: wrapped,
        );
      }
      if (builder != null) {
        return builder(dialogContext, wrapped);
      }
      return wrapped;
    },
  );
}
