import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';
import 'package:timezone/timezone.dart' as tz;

class FakeReminderPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<Map<String, dynamic>> zonedSchedules = [];

  @override
  Future<void> zonedSchedule({
    required int id,
    String? title,
    String? body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    zonedSchedules.add({
      'id': id,
      'title': title,
      'body': body,
      'scheduledDate': scheduledDate,
      'payload': payload,
    });
  }
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('bn');
  });

  final l10nEn = lookupAppLocalizations(const Locale('en'));
  final l10nBn = lookupAppLocalizations(const Locale('bn'));

  group('Dose Button State Tests', () {
    const pendingDose = DoseLogModel(
      id: '20261022_0800_med-1',
      medicineId: 'med-1',
      medicineName: 'Metformin',
      scheduledTime: '08:00',
      scheduledDate: '2026-10-22',
      scheduledAt: '2026-10-22T08:00:00+06:00',
      availableFrom: '2026-10-22T07:00:00+06:00',
      status: 'pending',
    );

    test('returns tooEarly when now is before available_from', () {
      final now = DateTime(2026, 10, 22, 6, 45);
      expect(
        resolveDoseButtonState(pendingDose, now: now),
        DoseButtonState.tooEarly,
      );
    });

    test('returns available when now equals or is after available_from', () {
      expect(
        resolveDoseButtonState(
          pendingDose,
          now: DateTime(2026, 10, 22, 7, 0),
        ),
        DoseButtonState.available,
      );
      expect(
        resolveDoseButtonState(
          pendingDose,
          now: DateTime(2026, 10, 22, 8, 5),
        ),
        DoseButtonState.available,
      );
    });

    test('returns available for missed dose after available_from', () {
      final missedDose = pendingDose.copyWith(status: 'missed');
      expect(
        resolveDoseButtonState(
          missedDose,
          now: DateTime(2026, 10, 22, 9, 0),
        ),
        DoseButtonState.available,
      );
    });

    test('returns taken when status is taken regardless of time', () {
      final takenDose = pendingDose.copyWith(status: 'taken');
      expect(
        resolveDoseButtonState(
          takenDose,
          now: DateTime(2026, 10, 22, 6, 0),
        ),
        DoseButtonState.taken,
      );
    });
  });

  group('Taken Time Choice Mapping & Validation Tests', () {
    const dose = DoseLogModel(
      id: '20261022_0800_med-1',
      medicineId: 'med-1',
      medicineName: 'Metformin',
      scheduledTime: '08:00',
      scheduledDate: '2026-10-22',
      scheduledAt: '2026-10-22T08:00:00+06:00',
      availableFrom: '2026-10-22T07:00:00+06:00',
      status: 'pending',
    );
    final now = DateTime(2026, 10, 22, 9, 15);

    test('justNow maps to now', () {
      final result = resolveTakenDateTimeForChoice(
        choice: TakenTimeChoice.justNow,
        dose: dose,
        now: now,
      );
      expect(result, equals(now));
      expect(formatDoseIsoTimestamp(result), '2026-10-22T09:15:00+06:00');
    });

    test('scheduledTime maps to scheduled_at on same day', () {
      final result = resolveTakenDateTimeForChoice(
        choice: TakenTimeChoice.scheduledTime,
        dose: dose,
        now: now,
      );
      expect(result, equals(DateTime(2026, 10, 22, 8, 0)));
      expect(formatDoseIsoTimestamp(result), '2026-10-22T08:00:00+06:00');
    });

    test('anotherTime maps customTime onto dose date', () {
      final result = resolveTakenDateTimeForChoice(
        choice: TakenTimeChoice.anotherTime,
        dose: dose,
        now: now,
        customTime: const TimeOfDay(hour: 8, minute: 35),
      );
      expect(result, equals(DateTime(2026, 10, 22, 8, 35)));
      expect(formatDoseIsoTimestamp(result), '2026-10-22T08:35:00+06:00');
    });

    test('validateCustomTakenTime rejects before available_from and future times', () {
      final earliest = resolveDoseAvailableFrom(dose)!;

      // Before available_from (06:59 < 07:00)
      final tooEarlyErr = validateCustomTakenTime(
        candidate: DateTime(2026, 10, 22, 6, 59),
        earliestAllowed: earliest,
        now: now,
        l10n: l10nEn,
      );
      expect(tooEarlyErr, equals('Time cannot be earlier than 7:00 AM'));

      // In future (09:16 > 09:15)
      final futureErr = validateCustomTakenTime(
        candidate: DateTime(2026, 10, 22, 9, 16),
        earliestAllowed: earliest,
        now: now,
        l10n: l10nEn,
      );
      expect(futureErr, equals('Time cannot be in the future'));

      // Exactly at boundaries (07:00 and 09:15)
      expect(
        validateCustomTakenTime(
          candidate: DateTime(2026, 10, 22, 7, 0),
          earliestAllowed: earliest,
          now: now,
          l10n: l10nEn,
        ),
        isNull,
      );
      expect(
        validateCustomTakenTime(
          candidate: DateTime(2026, 10, 22, 9, 15),
          earliestAllowed: earliest,
          now: now,
          l10n: l10nEn,
        ),
        isNull,
      );
    });
  });

  group('Undo Availability Tests', () {
    test('canUndoDose is true only when status is taken and canUndo is true', () {
      const takenUndoable = DoseLogModel(
        id: 'd1',
        medicineId: 'm1',
        medicineName: 'Napa',
        scheduledTime: '08:00',
        status: 'taken',
        canUndo: true,
      );
      const takenNotUndoable = DoseLogModel(
        id: 'd2',
        medicineId: 'm1',
        medicineName: 'Napa',
        scheduledTime: '08:00',
        status: 'taken',
        canUndo: false,
      );
      const pendingWithFlag = DoseLogModel(
        id: 'd3',
        medicineId: 'm1',
        medicineName: 'Napa',
        scheduledTime: '08:00',
        status: 'pending',
        canUndo: true,
      );
      const missedDose = DoseLogModel(
        id: 'd4',
        medicineId: 'm1',
        medicineName: 'Napa',
        scheduledTime: '08:00',
        status: 'missed',
        canUndo: false,
      );

      expect(canUndoDose(takenUndoable), isTrue);
      expect(canUndoDose(takenNotUndoable), isFalse);
      expect(canUndoDose(pendingWithFlag), isFalse);
      expect(canUndoDose(missedDose), isFalse);
    });
  });

  group('Dose Chip Text Tests (en & bn)', () {
    test('formats on-time taken chip: Taken 8:05 AM', () {
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T08:05:05+06:00',
        ),
        equals('Taken 8:05 AM'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nBn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T08:05:05+06:00',
        ),
        contains('নেওয়া হয়েছে'),
      );
    });

    test('formats taken late chip: Taken late 9:40 AM', () {
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'taken',
          isLate: true,
          takenAt: '2026-10-22T09:40:00+06:00',
          recordedAt: '2026-10-22T09:40:05+06:00',
        ),
        equals('Taken late 9:40 AM'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nBn,
          status: 'taken',
          isLate: true,
          takenAt: '2026-10-22T09:40:00+06:00',
          recordedAt: '2026-10-22T09:40:05+06:00',
        ),
        contains('দেরিতে নেওয়া হয়েছে'),
      );
    });

    test('formats recorded-later chip when recording gap is large or recorded_after_alert', () {
      // Large recording gap: 08:05 -> 09:15 (70 minutes)
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T09:15:00+06:00',
        ),
        equals('Taken 8:05 AM (recorded later)'),
      );
      expect(
        formatDoseRecordedAtLabel(
          l10n: l10nEn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T09:15:00+06:00',
        ),
        equals('Recorded at 9:15 AM'),
      );

      // recorded_after_alert == true even with small timestamp diff
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T08:35:00+06:00',
          recordedAfterAlert: true,
        ),
        equals('Taken 8:05 AM (recorded later)'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nBn,
          status: 'taken',
          isLate: false,
          takenAt: '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T09:15:00+06:00',
        ),
        contains('পরে নথিভুক্ত'),
      );
    });

    test('formats Missed and Pending chips', () {
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'missed',
          isLate: false,
        ),
        equals('Missed'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nEn,
          status: 'pending',
          isLate: false,
        ),
        equals('Pending'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nBn,
          status: 'missed',
          isLate: false,
        ),
        equals('বাদ পড়েছে'),
      );
      expect(
        formatDoseChipText(
          l10n: l10nBn,
          status: 'pending',
          isLate: false,
        ),
        equals('অপেক্ষমাণ'),
      );
    });
  });

  group('ReminderScheduler.restoreReminderForDose Tests', () {
    test('restores primary and +15 min follow-up reminders when scheduled time is in the future', () async {
      final plugin = FakeReminderPlugin();
      final scheduler = ReminderScheduler(notificationsPlugin: plugin);

      const dose = DoseLogModel(
        id: '20261022_2000_med-1',
        medicineId: 'med-1',
        medicineName: 'Metformin',
        dose: '500mg',
        scheduledTime: '20:00',
        scheduledDate: '2026-10-22',
        scheduledAt: '2026-10-22T20:00:00+06:00',
        status: 'pending',
      );

      final restored = await scheduler.restoreReminderForDose(
        dose,
        languageCode: 'en',
        referenceNow: DateTime(2026, 10, 22, 19, 15),
      );

      expect(restored, isTrue);
      expect(plugin.zonedSchedules.length, equals(2));
      expect(
        plugin.zonedSchedules[0]['id'],
        equals(
          generateNotificationId('med-1', '20:00', DateTime(2026, 10, 22)),
        ),
      );
      expect(
        plugin.zonedSchedules[1]['id'],
        equals(
          generateFollowupNotificationId(
            'med-1',
            '20:00',
            DateTime(2026, 10, 22),
          ),
        ),
      );
    });

    test('restores only +15 min follow-up when scheduled time passed but follow-up is in future', () async {
      final plugin = FakeReminderPlugin();
      final scheduler = ReminderScheduler(notificationsPlugin: plugin);

      const dose = DoseLogModel(
        id: '20261022_2000_med-1',
        medicineId: 'med-1',
        medicineName: 'Metformin',
        dose: '500mg',
        scheduledTime: '20:00',
        scheduledDate: '2026-10-22',
        scheduledAt: '2026-10-22T20:00:00+06:00',
        status: 'pending',
      );

      final restored = await scheduler.restoreReminderForDose(
        dose,
        languageCode: 'en',
        referenceNow: DateTime(2026, 10, 22, 20, 5),
      );

      expect(restored, isTrue);
      expect(plugin.zonedSchedules.length, equals(1));
      expect(
        plugin.zonedSchedules.first['id'],
        equals(
          generateFollowupNotificationId(
            'med-1',
            '20:00',
            DateTime(2026, 10, 22),
          ),
        ),
      );
    });

    test('does not schedule reminder when scheduled time and +15 min follow-up are both in the past', () async {
      final plugin = FakeReminderPlugin();
      final scheduler = ReminderScheduler(notificationsPlugin: plugin);

      const dose = DoseLogModel(
        id: '20261022_0800_med-1',
        medicineId: 'med-1',
        medicineName: 'Metformin',
        dose: '500mg',
        scheduledTime: '08:00',
        scheduledDate: '2026-10-22',
        scheduledAt: '2026-10-22T08:00:00+06:00',
        status: 'pending',
      );

      final restored = await scheduler.restoreReminderForDose(
        dose,
        languageCode: 'en',
        referenceNow: DateTime(2026, 10, 22, 9, 0),
      );

      expect(restored, isFalse);
      expect(plugin.zonedSchedules, isEmpty);
    });
  });
}
