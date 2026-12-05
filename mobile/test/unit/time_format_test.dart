import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('bn');
  });

  group('HH:MM <-> TimeOfDay mapper', () {
    test('parses stored 24-hour HH:MM strings into TimeOfDay', () {
      expect(
        storageStringToTimeOfDay('00:00'),
        const TimeOfDay(hour: 0, minute: 0),
      );
      expect(
        storageStringToTimeOfDay('00:30'),
        const TimeOfDay(hour: 0, minute: 30),
      );
      expect(
        storageStringToTimeOfDay('12:00'),
        const TimeOfDay(hour: 12, minute: 0),
      );
      expect(
        storageStringToTimeOfDay('13:05'),
        const TimeOfDay(hour: 13, minute: 5),
      );
      expect(
        storageStringToTimeOfDay('23:59'),
        const TimeOfDay(hour: 23, minute: 59),
      );
    });

    test('converts TimeOfDay back to 24-hour HH:MM storage strings', () {
      // Picker result 12:00 AM -> TimeOfDay(hour: 0, minute: 0) -> "00:00"
      expect(
        timeOfDayToStorageString(const TimeOfDay(hour: 0, minute: 0)),
        '00:00',
      );
      expect(
        timeOfDayToStorageString(const TimeOfDay(hour: 0, minute: 30)),
        '00:30',
      );
      expect(
        timeOfDayToStorageString(const TimeOfDay(hour: 12, minute: 0)),
        '12:00',
      );
      expect(
        timeOfDayToStorageString(const TimeOfDay(hour: 13, minute: 5)),
        '13:05',
      );
      expect(
        timeOfDayToStorageString(const TimeOfDay(hour: 23, minute: 59)),
        '23:59',
      );
    });
  });

  group('formatStorageTime and formatTime (English)', () {
    const cases = <(String, TimeOfDay, String)>[
      ('00:00', TimeOfDay(hour: 0, minute: 0), '12:00 AM'),
      ('00:30', TimeOfDay(hour: 0, minute: 30), '12:30 AM'),
      ('12:00', TimeOfDay(hour: 12, minute: 0), '12:00 PM'),
      ('13:05', TimeOfDay(hour: 13, minute: 5), '1:05 PM'),
      ('23:59', TimeOfDay(hour: 23, minute: 59), '11:59 PM'),
    ];

    test('formats HH:MM, TimeOfDay, and DateTime into 12-hour AM/PM', () {
      for (final (hhmm, tod, expected) in cases) {
        expect(formatStorageTime(hhmm, locale: 'en'), expected);
        expect(formatTime(tod, locale: 'en'), expected);
        expect(
          formatTime(DateTime(2026, 10, 22, tod.hour, tod.minute), locale: 'en'),
          expected,
        );
      }
    });
  });

  group('formatStorageTime and formatTime (Bangla)', () {
    final expectedBn = <String, (String digitsPart, DateTime dt)>{
      '00:00': ('১২:০০', DateTime(2026, 10, 22, 0, 0)),
      '00:30': ('১২:৩০', DateTime(2026, 10, 22, 0, 30)),
      '12:00': ('১২:০০', DateTime(2026, 10, 22, 12, 0)),
      '13:05': ('১:০৫', DateTime(2026, 10, 22, 13, 5)),
      '23:59': ('১১:৫৯', DateTime(2026, 10, 22, 23, 59)),
    };

    test('formats with Bangla digits and intl localized AM/PM text', () {
      final amText = DateFormat.jm('bn')
          .format(DateTime(2026, 10, 22, 0, 0))
          .replaceAll('\u202F', ' ')
          .replaceAll('\u00A0', ' ');
      final pmText = DateFormat.jm('bn')
          .format(DateTime(2026, 10, 22, 12, 0))
          .replaceAll('\u202F', ' ')
          .replaceAll('\u00A0', ' ');
      // Confirm intl's bn jm pattern distinguishes AM vs PM.
      expect(amText, isNot(equals(pmText)));

      for (final entry in expectedBn.entries) {
        final hhmm = entry.key;
        final (expectedDigits, dt) = entry.value;
        final tod = storageStringToTimeOfDay(hhmm);

        final fromStorage = formatStorageTime(hhmm, locale: 'bn');
        final fromTod = formatTime(tod, locale: 'bn');
        final fromDt = formatTime(dt, locale: 'bn');
        final intlExpected = localizeTimeDigits(
          DateFormat.jm('bn')
              .format(dt)
              .replaceAll('\u202F', ' ')
              .replaceAll('\u00A0', ' '),
          'bn',
        );

        expect(fromStorage, equals(intlExpected));
        expect(fromTod, equals(intlExpected));
        expect(fromDt, equals(intlExpected));
        expect(fromStorage, contains(expectedDigits));
        expect(RegExp(r'[0-9]').hasMatch(fromStorage), isFalse);
      }
    });
  });

  group('formatDateTime', () {
    test('formats DateTime in 12-hour AM/PM for en and bn', () {
      final dt = DateTime(2026, 10, 22, 13, 5);
      final enOut = formatDateTime(dt, locale: 'en');
      expect(enOut, contains('1:05 PM'));

      final bnOut = formatDateTime(dt, locale: 'bn');
      expect(bnOut, contains('১:০৫'));
      expect(RegExp(r'[0-9]').hasMatch(bnOut), isFalse);
    });
  });
}
