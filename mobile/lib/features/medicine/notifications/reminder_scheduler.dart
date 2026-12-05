import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

/// A scheduled reminder model containing all details for a notification instance.
class ScheduledReminder {
  final int id;
  final String medicineId;
  final String medicineName;
  final String dose;
  final DateTime scheduledTime;
  final String timeString;

  const ScheduledReminder({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    required this.dose,
    required this.scheduledTime,
    required this.timeString,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledReminder &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          medicineId == other.medicineId &&
          scheduledTime == other.scheduledTime;

  @override
  int get hashCode => id.hashCode ^ medicineId.hashCode ^ scheduledTime.hashCode;
}

/// Pure function: Generates a stable, deterministic 31-bit positive notification ID
/// derived from [medicineId], [time], and an optional [date].
///
/// Uses FNV-1a 32-bit hash algorithm masked to 31 bits (0 to 0x7FFFFFFF) to ensure
/// compatibility with Android's 32-bit signed integer notification ID requirement.
int generateNotificationId(
  String medicineId,
  String time, [
  DateTime? date,
]) {
  final datePart = date != null
      ? '${date.year.toString().padLeft(4, '0')}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}'
      : '';
  final key = '$medicineId#$time#$datePart';

  var hash = 0x811c9dc5;
  for (var i = 0; i < key.length; i++) {
    hash ^= key.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

/// Pure function: Calculates scheduled reminder DateTimes for a single medicine
/// across the next [daysAhead] days (starting from [now]).
///
/// Rules:
/// - Inactive medicines return an empty list.
/// - Only scheduled times in the future (relative to [now]) are included.
/// - Dates before [medicine.startDate] or after [medicine.endDate] are excluded.
/// - Invalid time strings are ignored.
/// - Results are sorted chronologically.
List<DateTime> calculateScheduledTimesForMedicine({
  required MedicineModel medicine,
  required DateTime now,
  int daysAhead = 7,
}) {
  if (!medicine.isActive) return [];
  if (medicine.times.isEmpty) return [];

  final results = <DateTime>[];

  DateTime? startDate;
  if (medicine.startDate.isNotEmpty) {
    startDate = DateTime.tryParse(medicine.startDate);
  }

  DateTime? endDate;
  if (medicine.endDate != null && medicine.endDate!.isNotEmpty) {
    endDate = DateTime.tryParse(medicine.endDate!);
  }

  for (int dayOffset = 0; dayOffset < daysAhead; dayOffset++) {
    final targetDate = DateTime(now.year, now.month, now.day + dayOffset);

    // Filter by start_date (date-only comparison)
    if (startDate != null) {
      final startOnly = DateTime(startDate.year, startDate.month, startDate.day);
      if (targetDate.isBefore(startOnly)) continue;
    }

    // Filter by end_date (date-only comparison)
    if (endDate != null) {
      final endOnly = DateTime(endDate.year, endDate.month, endDate.day);
      if (targetDate.isAfter(endOnly)) continue;
    }

    for (final timeStr in medicine.times) {
      final parts = timeStr.trim().split(':');
      if (parts.length != 2) continue;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) continue;
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) continue;

      final scheduledDateTime = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
        hour,
        minute,
      );

      // Only include future times
      if (scheduledDateTime.isAfter(now)) {
        results.add(scheduledDateTime);
      }
    }
  }

  results.sort();
  return results;
}

/// Pure function: Aggregates and calculates all reminder instances for a list of medicines
/// across the next [daysAhead] days, generating stable IDs for each.
List<ScheduledReminder> calculateRemindersForMedicines({
  required List<MedicineModel> medicines,
  required DateTime now,
  int daysAhead = 7,
}) {
  final reminders = <ScheduledReminder>[];

  for (final med in medicines) {
    final times = calculateScheduledTimesForMedicine(
      medicine: med,
      now: now,
      daysAhead: daysAhead,
    );
    for (final time in times) {
      final timeStr =
          '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
      final id = generateNotificationId(med.id, timeStr, time);
      reminders.add(ScheduledReminder(
        id: id,
        medicineId: med.id,
        medicineName: med.name,
        dose: med.dose,
        scheduledTime: time,
        timeString: timeStr,
      ));
    }
  }

  reminders.sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
  return reminders;
}

/// Pure function: Generates the notification title in Bangla or English.
String buildReminderTitle({String? languageCode}) {
  if (languageCode == 'bn') {
    return 'ওষুধের সময়';
  }
  return 'Medicine Reminder';
}

/// Pure function: Generates the notification body in Bangla or English (`"Time for <name>, <dose>"`).
String buildReminderBody({
  required String medicineName,
  required String dose,
  String? languageCode,
}) {
  if (languageCode == 'bn') {
    return '$medicineName, $dose নেওয়ার সময় হয়েছে';
  }
  return 'Time for $medicineName, $dose';
}

/// Service class responsible for scheduling and canceling local medicine reminders.
class ReminderScheduler {
  final FlutterLocalNotificationsPlugin notificationsPlugin;

  static const String channelId = 'medicine_reminders';
  static const String channelName = 'Medicine Reminders';
  static const String channelDescription =
      'Notifications for scheduled medicine doses';

  static const AndroidNotificationDetails androidNotificationDetails =
      AndroidNotificationDetails(
    channelId,
    channelName,
    channelDescription: channelDescription,
    importance: Importance.high,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  static const DarwinNotificationDetails darwinNotificationDetails =
      DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
  );

  static const NotificationDetails notificationDetails = NotificationDetails(
    android: androidNotificationDetails,
    iOS: darwinNotificationDetails,
  );

  ReminderScheduler({FlutterLocalNotificationsPlugin? notificationsPlugin})
      : notificationsPlugin =
            notificationsPlugin ?? FlutterLocalNotificationsPlugin();

  /// Cancels all existing medicine reminders and schedules notifications for the next 7 days.
  Future<int> rescheduleAll(
    List<MedicineModel> medicines, {
    String? languageCode,
    DateTime? referenceNow,
  }) async {
    try {
      // 1. Cancel all existing medicine reminders
      await notificationsPlugin.cancelAll();

      // 2. Determine schedule mode based on exact alarm permission
      var scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final androidPlugin = notificationsPlugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>();
          final canExact =
              await androidPlugin?.canScheduleExactNotifications() ?? false;
          if (canExact) {
            scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
          }
        } catch (_) {}
      }

      // 3. Calculate reminders for next 7 days
      NotificationService.initializeTimezones();
      final now = referenceNow ?? DateTime.now();
      final reminders = calculateRemindersForMedicines(
        medicines: medicines,
        now: now,
        daysAhead: 7,
      );

      // 4. Schedule each notification
      int scheduledCount = 0;
      for (final reminder in reminders) {
        final tzScheduledDate =
            tz.TZDateTime.from(reminder.scheduledTime, tz.local);
        await notificationsPlugin.zonedSchedule(
          id: reminder.id,
          title: buildReminderTitle(languageCode: languageCode),
          body: buildReminderBody(
            medicineName: reminder.medicineName,
            dose: reminder.dose,
            languageCode: languageCode,
          ),
          scheduledDate: tzScheduledDate,
          notificationDetails: notificationDetails,
          androidScheduleMode: scheduleMode,
          payload: jsonEncode({
            'type': 'medicine_reminder',
            'medicine_id': reminder.medicineId,
            'route': '/medicines',
          }),
        );
        scheduledCount++;
      }

      return scheduledCount;
    } catch (e) {
      debugPrint('ReminderScheduler.rescheduleAll error: $e');
      return 0;
    }
  }

  /// Schedules a test notification 10 seconds from now (for debug builds).
  Future<void> scheduleTestReminder({String? languageCode}) async {
    try {
      NotificationService.initializeTimezones();
      final now = DateTime.now();
      final testTime = now.add(const Duration(seconds: 10));
      final tzScheduledDate = tz.TZDateTime.from(testTime, tz.local);

      var scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final androidPlugin = notificationsPlugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>();
          final canExact =
              await androidPlugin?.canScheduleExactNotifications() ?? false;
          if (canExact) {
            scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
          }
        } catch (_) {}
      }

      await notificationsPlugin.zonedSchedule(
        id: 999999,
        title: buildReminderTitle(languageCode: languageCode),
        body: buildReminderBody(
          medicineName: 'Napa',
          dose: '500mg',
          languageCode: languageCode,
        ),
        scheduledDate: tzScheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: scheduleMode,
        payload: jsonEncode({
          'type': 'medicine_reminder',
          'medicine_id': 'test-reminder-napa',
          'route': '/medicines',
        }),
      );
    } catch (e) {
      debugPrint('ReminderScheduler.scheduleTestReminder error: $e');
    }
  }

  /// Checks if the app has permission to schedule exact notifications on Android.
  Future<bool> canScheduleExactAlarms() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return await androidPlugin?.canScheduleExactNotifications() ?? true;
    }
    return true;
  }

  /// Opens the system settings page for exact alarms on Android.
  Future<void> openExactAlarmSettings() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestExactAlarmsPermission();
    }
  }

  /// Cancels any scheduled local notification for a specific dose instance.
  Future<void> cancelReminderForDose(DoseLogModel dose) async {
    try {
      DateTime date;
      if (dose.scheduledDate != null && dose.scheduledDate!.isNotEmpty) {
        date = DateTime.tryParse(dose.scheduledDate!) ?? DateTime.now();
      } else if (dose.scheduledAt != null && dose.scheduledAt!.isNotEmpty) {
        date = DateTime.tryParse(dose.scheduledAt!) ?? DateTime.now();
      } else {
        date = DateTime.now();
      }
      final id = generateNotificationId(dose.medicineId, dose.scheduledTime, date);
      await notificationsPlugin.cancel(id: id);
      debugPrint('Cancelled notification id=$id for dose=${dose.id}');
    } catch (e) {
      debugPrint('ReminderScheduler.cancelReminderForDose error: $e');
    }
  }

  /// Restores the local reminder for a specific dose if its scheduled time is still in the future.
  Future<bool> restoreReminderForDose(
    DoseLogModel dose, {
    List<MedicineModel>? medicines,
    String? languageCode,
    DateTime? referenceNow,
  }) async {
    try {
      NotificationService.initializeTimezones();
      final now = referenceNow ?? nowDhakaWallClock();
      final scheduledDt = resolveDoseScheduledDateTime(
        dose,
        referenceNow: now,
      );
      if (scheduledDt == null || !scheduledDt.isAfter(now)) {
        return false;
      }

      var doseText = dose.dose ?? '';
      if (doseText.isEmpty && medicines != null) {
        for (final med in medicines) {
          if (med.id == dose.medicineId) {
            doseText = med.dose;
            break;
          }
        }
      }

      var scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final androidPlugin = notificationsPlugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>();
          final canExact =
              await androidPlugin?.canScheduleExactNotifications() ?? false;
          if (canExact) {
            scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
          }
        } catch (_) {}
      }

      final id = generateNotificationId(
        dose.medicineId,
        dose.scheduledTime,
        scheduledDt,
      );
      final tzScheduledDate = tz.TZDateTime(
        tz.local,
        scheduledDt.year,
        scheduledDt.month,
        scheduledDt.day,
        scheduledDt.hour,
        scheduledDt.minute,
        scheduledDt.second,
      );

      await notificationsPlugin.zonedSchedule(
        id: id,
        title: buildReminderTitle(languageCode: languageCode),
        body: buildReminderBody(
          medicineName: dose.medicineName,
          dose: doseText,
          languageCode: languageCode,
        ),
        scheduledDate: tzScheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: scheduleMode,
        payload: jsonEncode({
          'type': 'medicine_reminder',
          'medicine_id': dose.medicineId,
          'dose_log_id': dose.id,
          'route': '/medicines',
        }),
      );
      debugPrint('Restored notification id=$id for dose=${dose.id}');
      return true;
    } catch (e) {
      debugPrint('ReminderScheduler.restoreReminderForDose error: $e');
      return false;
    }
  }
}

/// Provider for ReminderScheduler.
final reminderSchedulerProvider = Provider<ReminderScheduler>((ref) {
  final plugin = ref.watch(flutterLocalNotificationsPluginProvider);
  return ReminderScheduler(notificationsPlugin: plugin);
});
