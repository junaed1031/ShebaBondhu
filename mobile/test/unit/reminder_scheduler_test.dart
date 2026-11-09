import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';

void main() {
  group('ReminderScheduler Pure Functions: ID Generation', () {
    test('is deterministic: returns exact same ID for identical inputs', () {
      final id1 = generateNotificationId('med-001', '08:00');
      final id2 = generateNotificationId('med-001', '08:00');
      expect(id1, equals(id2));

      final date = DateTime(2026, 11, 9);
      final idWithDate1 = generateNotificationId('med-001', '08:00', date);
      final idWithDate2 = generateNotificationId('med-001', '08:00', date);
      expect(idWithDate1, equals(idWithDate2));
    });

    test('returns different IDs for different medicine IDs', () {
      final id1 = generateNotificationId('med-001', '08:00');
      final id2 = generateNotificationId('med-002', '08:00');
      expect(id1, isNot(equals(id2)));
    });

    test('returns different IDs for different times on same medicine', () {
      final idMorning = generateNotificationId('med-001', '08:00');
      final idEvening = generateNotificationId('med-001', '20:00');
      expect(idMorning, isNot(equals(idEvening)));
    });

    test('returns different IDs for different dates for same medicine and time', () {
      final day1 = DateTime(2026, 11, 9);
      final day2 = DateTime(2026, 11, 10);

      final idDay1 = generateNotificationId('med-001', '08:00', day1);
      final idDay2 = generateNotificationId('med-001', '08:00', day2);

      expect(idDay1, isNot(equals(idDay2)));
    });

    test('generates 7 distinct IDs across 7 consecutive days', () {
      final ids = <int>{};
      final baseDate = DateTime(2026, 11, 9);

      for (int i = 0; i < 7; i++) {
        final date = DateTime(baseDate.year, baseDate.month, baseDate.day + i);
        final id = generateNotificationId('med-001', '08:00', date);
        ids.add(id);
      }

      expect(ids.length, equals(7), reason: 'All 7 days must have unique IDs');
    });

    test('always produces a positive 31-bit integer for Android notification compatibility', () {
      final testCases = [
        ('med-001', '08:00', DateTime(2026, 1, 1)),
        ('very-long-medicine-identifier-xyz-9999', '23:59', DateTime(2026, 12, 31)),
        ('', '', null),
        ('a', '1', DateTime(2030, 6, 15)),
      ];

      for (final tc in testCases) {
        final id = generateNotificationId(tc.$1, tc.$2, tc.$3);
        expect(id, isNonNegative);
        expect(id, lessThanOrEqualTo(0x7FFFFFFF));
      }
    });
  });

  group('ReminderScheduler Pure Functions: Time Calculation', () {
    const activeMedicine = MedicineModel(
      id: 'med-metformin',
      name: 'Metformin',
      dose: '500mg',
      frequency: 'twice',
      times: ['08:00', '20:00'],
      startDate: '2026-11-01',
      isActive: true,
    );

    test('skips past doses on current day and includes future doses', () {
      // Current time is 10:30 AM on 2026-11-09
      final now = DateTime(2026, 11, 9, 10, 30);

      final scheduledTimes = calculateScheduledTimesForMedicine(
        medicine: activeMedicine,
        now: now,
        daysAhead: 7,
      );

      // On day 0 (Nov 9): 08:00 is in past -> skipped; 20:00 is in future -> included.
      // On days 1..6 (Nov 10-15): both 08:00 and 20:00 are in future -> 6 days * 2 = 12.
      // Total: 1 + 12 = 13 scheduled instances.
      expect(scheduledTimes.length, equals(13));

      // First scheduled time should be today at 20:00
      expect(scheduledTimes.first, equals(DateTime(2026, 11, 9, 20, 0)));
      // Second scheduled time should be tomorrow at 08:00
      expect(scheduledTimes[1], equals(DateTime(2026, 11, 10, 8, 0)));
      // Last scheduled time should be day 6 at 20:00
      expect(scheduledTimes.last, equals(DateTime(2026, 11, 15, 20, 0)));
    });

    test('includes all doses when now is before first scheduled time today', () {
      // Current time is 06:00 AM on 2026-11-09 (before 08:00)
      final now = DateTime(2026, 11, 9, 6, 0);

      final scheduledTimes = calculateScheduledTimesForMedicine(
        medicine: activeMedicine,
        now: now,
        daysAhead: 7,
      );

      // 7 days * 2 times = 14 scheduled instances
      expect(scheduledTimes.length, equals(14));
      expect(scheduledTimes.first, equals(DateTime(2026, 11, 9, 8, 0)));
    });

    test('skips all doses today when now is after all scheduled times', () {
      // Current time is 22:00 (10:00 PM) on 2026-11-09 (after 20:00)
      final now = DateTime(2026, 11, 9, 22, 0);

      final scheduledTimes = calculateScheduledTimesForMedicine(
        medicine: activeMedicine,
        now: now,
        daysAhead: 7,
      );

      // Day 0: 0 instances. Days 1..6: 6 * 2 = 12 instances.
      expect(scheduledTimes.length, equals(12));
      expect(scheduledTimes.first, equals(DateTime(2026, 11, 10, 8, 0)));
    });

    test('returns empty list for inactive medicine', () {
      final inactiveMed = activeMedicine.copyWith(isActive: false);
      final now = DateTime(2026, 11, 9, 10, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: inactiveMed,
        now: now,
      );

      expect(times, isEmpty);
    });

    test('returns empty list when medicine has no times', () {
      final noTimesMed = activeMedicine.copyWith(times: []);
      final now = DateTime(2026, 11, 9, 10, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: noTimesMed,
        now: now,
      );

      expect(times, isEmpty);
    });

    test('respects startDate: does not schedule before medicine start date', () {
      // Medicine starts in 2 days (Nov 11)
      final futureStartMed = activeMedicine.copyWith(startDate: '2026-11-11');
      final now = DateTime(2026, 11, 9, 6, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: futureStartMed,
        now: now,
        daysAhead: 7,
      );

      // Days Nov 9 and Nov 10 are skipped.
      // Nov 11, 12, 13, 14, 15 (5 days * 2 = 10 instances)
      expect(times.length, equals(10));
      expect(times.first, equals(DateTime(2026, 11, 11, 8, 0)));
    });

    test('respects endDate: does not schedule after medicine end date', () {
      // Medicine ends in 2 days (Nov 11)
      final endingMed = activeMedicine.copyWith(
        startDate: '2026-11-01',
        endDate: '2026-11-11',
      );
      final now = DateTime(2026, 11, 9, 6, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: endingMed,
        now: now,
        daysAhead: 7,
      );

      // Only Nov 9, 10, 11 (3 days * 2 = 6 instances)
      expect(times.length, equals(6));
      expect(times.last, equals(DateTime(2026, 11, 11, 20, 0)));
    });

    test('handles invalid time strings gracefully without throwing', () {
      final malformedMed = activeMedicine.copyWith(
        times: ['invalid', '25:00', '12:65', '08:00', 'bad:format:time'],
      );
      final now = DateTime(2026, 11, 9, 6, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: malformedMed,
        now: now,
        daysAhead: 7,
      );

      // Only '08:00' is valid -> 7 instances
      expect(times.length, equals(7));
      for (final t in times) {
        expect(t.hour, equals(8));
        expect(t.minute, equals(0));
      }
    });

    test('results are sorted in ascending chronological order', () {
      final unsortedMed = activeMedicine.copyWith(
        times: ['21:00', '07:30', '14:00'],
      );
      final now = DateTime(2026, 11, 9, 6, 0);

      final times = calculateScheduledTimesForMedicine(
        medicine: unsortedMed,
        now: now,
        daysAhead: 3,
      );

      for (int i = 0; i < times.length - 1; i++) {
        expect(times[i].isBefore(times[i + 1]), isTrue);
      }
    });
  });

  group('ReminderScheduler Pure Functions: Multi-Medicine Calculation', () {
    test('aggregates and sorts reminders across multiple active medicines', () {
      final med1 = const MedicineModel(
        id: 'med-1',
        name: 'Metformin',
        dose: '500mg',
        frequency: 'once',
        times: ['08:00'],
        startDate: '2026-11-01',
        isActive: true,
      );
      final med2 = const MedicineModel(
        id: 'med-2',
        name: 'Losartan',
        dose: '50mg',
        frequency: 'once',
        times: ['20:00'],
        startDate: '2026-11-01',
        isActive: true,
      );
      final inactiveMed = const MedicineModel(
        id: 'med-3',
        name: 'OldMed',
        dose: '10mg',
        frequency: 'once',
        times: ['12:00'],
        startDate: '2026-11-01',
        isActive: false,
      );

      final now = DateTime(2026, 11, 9, 6, 0);
      final reminders = calculateRemindersForMedicines(
        medicines: [med1, med2, inactiveMed],
        now: now,
        daysAhead: 2,
      );

      // Inactive med produces 0.
      // med1: 2 days * 1 = 2 (08:00).
      // med2: 2 days * 1 = 2 (20:00).
      // Total: 4 reminders.
      expect(reminders.length, equals(4));

      // Sorted chronologically:
      // 1. Nov 9, 08:00 Metformin
      // 2. Nov 9, 20:00 Losartan
      // 3. Nov 10, 08:00 Metformin
      // 4. Nov 10, 20:00 Losartan
      expect(reminders[0].medicineName, equals('Metformin'));
      expect(reminders[0].scheduledTime, equals(DateTime(2026, 11, 9, 8, 0)));
      expect(reminders[1].medicineName, equals('Losartan'));
      expect(reminders[1].scheduledTime, equals(DateTime(2026, 11, 9, 20, 0)));
      expect(reminders[2].medicineName, equals('Metformin'));
      expect(reminders[2].scheduledTime, equals(DateTime(2026, 11, 10, 8, 0)));
      expect(reminders[3].medicineName, equals('Losartan'));
      expect(reminders[3].scheduledTime, equals(DateTime(2026, 11, 10, 20, 0)));

      // Stable IDs generated and non-negative
      for (final r in reminders) {
        expect(r.id, isNonNegative);
      }
    });
  });

  group('ReminderScheduler Title and Body Formatting', () {
    test('formats English title and body correctly ("Time for <name>, <dose>")', () {
      final title = buildReminderTitle(languageCode: 'en');
      final body = buildReminderBody(
        medicineName: 'Metformin',
        dose: '500mg',
        languageCode: 'en',
      );

      expect(title, equals('Medicine Reminder'));
      expect(body, equals('Time for Metformin, 500mg'));
    });

    test('formats Bangla title and body correctly', () {
      final title = buildReminderTitle(languageCode: 'bn');
      final body = buildReminderBody(
        medicineName: 'মেটফরমিন',
        dose: '৫০০মিগ্রা',
        languageCode: 'bn',
      );

      expect(title, equals('ওষুধের সময়'));
      expect(body, equals('মেটফরমিন, ৫০০মিগ্রা নেওয়ার সময় হয়েছে'));
    });

    test('defaults to English when languageCode is null or unsupported', () {
      final title = buildReminderTitle(languageCode: null);
      final body = buildReminderBody(
        medicineName: 'Napa',
        dose: '500mg',
        languageCode: null,
      );

      expect(title, equals('Medicine Reminder'));
      expect(body, equals('Time for Napa, 500mg'));
    });
  });
}

