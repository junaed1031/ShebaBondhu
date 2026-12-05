import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

const Duration followupReminderDelay = Duration(minutes: 15);

/// A scheduled reminder model containing all details for a notification instance.
class ScheduledReminder {
  final int id;
  final String medicineId;
  final String medicineName;
  final String dose;
  final DateTime scheduledTime;
  final String timeString;
  final bool isFollowup;
  final String? doseLogId;
  final int? primaryNotificationId;
  final int? followupNotificationId;

  const ScheduledReminder({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    required this.dose,
    required this.scheduledTime,
    required this.timeString,
    this.isFollowup = false,
    this.doseLogId,
    this.primaryNotificationId,
    this.followupNotificationId,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScheduledReminder &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          medicineId == other.medicineId &&
          scheduledTime == other.scheduledTime &&
          isFollowup == other.isFollowup &&
          doseLogId == other.doseLogId;

  @override
  int get hashCode =>
      id.hashCode ^
      medicineId.hashCode ^
      scheduledTime.hashCode ^
      isFollowup.hashCode ^
      doseLogId.hashCode;
}

int _fnv1a31(String key) {
  var hash = 0x811c9dc5;
  for (var i = 0; i < key.length; i++) {
    hash ^= key.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

String _formatDateKey(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}'
      '${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}';
}

String _formatDateIsoKey(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

String? _normalizeTimeKey(String rawTime) {
  final parts = rawTime.trim().split(':');
  if (parts.length != 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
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
  final datePart = date != null ? _formatDateKey(date) : '';
  return _fnv1a31('$medicineId#$time#$datePart');
}

/// Pure function: Generates a stable, deterministic 31-bit positive notification ID
/// for the +15 minute follow-up reminder associated with [medicineId], [time], and [date].
int generateFollowupNotificationId(
  String medicineId,
  String time, [
  DateTime? date,
]) {
  final datePart = date != null ? _formatDateKey(date) : '';
  final primaryId = generateNotificationId(medicineId, time, date);
  final followupId = _fnv1a31('$medicineId#$time#$datePart#followup');
  if (followupId == primaryId) {
    return (followupId + 1) & 0x7FFFFFFF;
  }
  return followupId;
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

DateTime _resolveDoseDate(DoseLogModel dose, DateTime fallbackNow) {
  if (dose.scheduledDate != null && dose.scheduledDate!.trim().isNotEmpty) {
    final parsed = DateTime.tryParse(dose.scheduledDate!.trim());
    if (parsed != null) return parsed;
  }
  final fromScheduledAt = parseDoseTimestamp(dose.scheduledAt);
  if (fromScheduledAt != null) return fromScheduledAt;
  final fromAvailableFrom = parseDoseTimestamp(dose.availableFrom);
  if (fromAvailableFrom != null) return fromAvailableFrom;
  return fallbackNow;
}

/// Pure function: Aggregates and calculates all primary and +15 min follow-up
/// reminder instances for a list of medicines across the next [daysAhead] days.
///
/// If [todayDoses] is provided, matching doses get their `doseLogId` attached
/// and already-taken doses are skipped.
List<ScheduledReminder> calculateRemindersForMedicines({
  required List<MedicineModel> medicines,
  required DateTime now,
  int daysAhead = 7,
  List<DoseLogModel>? todayDoses,
}) {
  final doseLookup = <String, DoseLogModel>{};
  if (todayDoses != null) {
    for (final dose in todayDoses) {
      final timeKey = _normalizeTimeKey(dose.scheduledTime);
      if (timeKey == null) continue;
      final dateKey = _formatDateIsoKey(_resolveDoseDate(dose, now));
      doseLookup['${dose.medicineId}|$timeKey|$dateKey'] = dose;
    }
  }

  final reminders = <ScheduledReminder>[];

  for (final med in medicines) {
    if (!med.isActive || med.times.isEmpty) continue;

    DateTime? startDate;
    if (med.startDate.isNotEmpty) {
      startDate = DateTime.tryParse(med.startDate);
    }

    DateTime? endDate;
    if (med.endDate != null && med.endDate!.isNotEmpty) {
      endDate = DateTime.tryParse(med.endDate!);
    }

    for (int dayOffset = 0; dayOffset < daysAhead; dayOffset++) {
      final targetDate = DateTime(now.year, now.month, now.day + dayOffset);

      if (startDate != null) {
        final startOnly =
            DateTime(startDate.year, startDate.month, startDate.day);
        if (targetDate.isBefore(startOnly)) continue;
      }

      if (endDate != null) {
        final endOnly = DateTime(endDate.year, endDate.month, endDate.day);
        if (targetDate.isAfter(endOnly)) continue;
      }

      final targetDateKey = _formatDateIsoKey(targetDate);

      for (final rawTime in med.times) {
        final timeStr = _normalizeTimeKey(rawTime);
        if (timeStr == null) continue;

        final parts = timeStr.split(':');
        final hour = int.parse(parts[0]);
        final minute = int.parse(parts[1]);

        final baseTime = DateTime(
          targetDate.year,
          targetDate.month,
          targetDate.day,
          hour,
          minute,
        );
        final followupTime = baseTime.add(followupReminderDelay);

        final matchedDose = doseLookup['${med.id}|$timeStr|$targetDateKey'];
        if (matchedDose != null &&
            matchedDose.status.toLowerCase() == 'taken') {
          continue;
        }

        final doseLogId =
            matchedDose != null && matchedDose.id.trim().isNotEmpty
                ? matchedDose.id.trim()
                : null;
        final primaryId = generateNotificationId(med.id, timeStr, targetDate);
        final followupId =
            generateFollowupNotificationId(med.id, timeStr, targetDate);

        if (baseTime.isAfter(now)) {
          reminders.add(
            ScheduledReminder(
              id: primaryId,
              medicineId: med.id,
              medicineName: med.name,
              dose: med.dose,
              scheduledTime: baseTime,
              timeString: timeStr,
              isFollowup: false,
              doseLogId: doseLogId,
              primaryNotificationId: primaryId,
              followupNotificationId: followupId,
            ),
          );
        }

        if (followupTime.isAfter(now)) {
          reminders.add(
            ScheduledReminder(
              id: followupId,
              medicineId: med.id,
              medicineName: med.name,
              dose: med.dose,
              scheduledTime: followupTime,
              timeString: timeStr,
              isFollowup: true,
              doseLogId: doseLogId,
              primaryNotificationId: primaryId,
              followupNotificationId: followupId,
            ),
          );
        }
      }
    }
  }

  reminders.sort((a, b) {
    final cmp = a.scheduledTime.compareTo(b.scheduledTime);
    if (cmp != 0) return cmp;
    if (a.isFollowup != b.isFollowup) {
      return a.isFollowup ? 1 : -1;
    }
    return a.id.compareTo(b.id);
  });
  return reminders;
}

/// Pure function: Generates a generic, short notification title in Bangla or English.
String buildReminderTitle({String? languageCode, bool isFollowup = false}) {
  if (languageCode == 'bn') {
    return isFollowup ? 'ওষুধের রিমাইন্ডার' : 'ওষুধের সময়';
  }
  return isFollowup ? 'Medicine Follow-up' : 'Medicine Reminder';
}

/// Pure function: Generates a generic, short notification body in Bangla or English.
String buildReminderBody({String? languageCode, bool isFollowup = false}) {
  if (languageCode == 'bn') {
    return isFollowup ? 'আপনি কি ওষুধ খেয়েছেন?' : 'ওষুধ খাওয়ার সময় হয়েছে';
  }
  return isFollowup
      ? 'Did you take your medicine?'
      : 'Time to take your medicine';
}

NotificationDetails buildReminderNotificationDetails({
  required bool hasDoseLogId,
  String? languageCode,
}) {
  final actions = buildMedicineNotificationActions(
    hasDoseLogId: hasDoseLogId,
    languageCode: languageCode,
  );
  return NotificationDetails(
    android: AndroidNotificationDetails(
      ReminderScheduler.channelId,
      ReminderScheduler.channelName,
      channelDescription: ReminderScheduler.channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      actions: actions,
    ),
    iOS: ReminderScheduler.darwinNotificationDetails,
  );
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

  Future<AndroidScheduleMode> _resolveScheduleMode() async {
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
    return scheduleMode;
  }

  /// Cancels all existing medicine reminders and schedules notifications for the next 7 days.
  Future<int> rescheduleAll(
    List<MedicineModel> medicines, {
    List<DoseLogModel>? todayDoses,
    String? languageCode,
    DateTime? referenceNow,
  }) async {
    try {
      // 1. Cancel all existing medicine reminders
      await notificationsPlugin.cancelAll();

      // 2. Determine schedule mode based on exact alarm permission
      final scheduleMode = await _resolveScheduleMode();

      // 3. Calculate reminders for next 7 days
      NotificationService.initializeTimezones();
      final now = referenceNow ?? DateTime.now();
      final reminders = calculateRemindersForMedicines(
        medicines: medicines,
        now: now,
        daysAhead: 7,
        todayDoses: todayDoses,
      );

      // 4. Schedule each notification
      int scheduledCount = 0;
      for (final reminder in reminders) {
        final dt = reminder.scheduledTime;
        final tzScheduledDate = tz.TZDateTime(
          tz.local,
          dt.year,
          dt.month,
          dt.day,
          dt.hour,
          dt.minute,
          dt.second,
        );
        final hasDoseLogId =
            reminder.doseLogId != null && reminder.doseLogId!.isNotEmpty;
        final details = buildReminderNotificationDetails(
          hasDoseLogId: hasDoseLogId,
          languageCode: languageCode,
        );
        await notificationsPlugin.zonedSchedule(
          id: reminder.id,
          title: buildReminderTitle(
            languageCode: languageCode,
            isFollowup: reminder.isFollowup,
          ),
          body: buildReminderBody(
            languageCode: languageCode,
            isFollowup: reminder.isFollowup,
          ),
          scheduledDate: tzScheduledDate,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          payload: jsonEncode({
            'type': reminder.isFollowup
                ? 'medicine_reminder_followup'
                : 'medicine_reminder',
            'medicine_id': reminder.medicineId,
            if (hasDoseLogId) 'dose_log_id': reminder.doseLogId,
            'primary_notification_id':
                reminder.primaryNotificationId ?? reminder.id,
            if (reminder.followupNotificationId != null)
              'followup_notification_id': reminder.followupNotificationId,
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
  Future<void> scheduleTestReminder({
    String? languageCode,
    String? doseLogId,
  }) async {
    try {
      NotificationService.initializeTimezones();
      final now = DateTime.now();
      final testTime = now.add(const Duration(seconds: 10));
      final tzScheduledDate = tz.TZDateTime.from(testTime, tz.local);

      final scheduleMode = await _resolveScheduleMode();
      final trimmedDoseId = doseLogId?.trim();
      final hasDoseLogId = trimmedDoseId != null && trimmedDoseId.isNotEmpty;
      final details = buildReminderNotificationDetails(
        hasDoseLogId: hasDoseLogId,
        languageCode: languageCode,
      );

      await notificationsPlugin.zonedSchedule(
        id: 999999,
        title: buildReminderTitle(languageCode: languageCode),
        body: buildReminderBody(languageCode: languageCode),
        scheduledDate: tzScheduledDate,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        payload: jsonEncode({
          'type': 'medicine_reminder',
          'medicine_id': 'test-reminder-napa',
          if (hasDoseLogId) 'dose_log_id': trimmedDoseId,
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

  /// Cancels any scheduled local notification (primary and +15 min follow-up) for a specific dose instance.
  Future<void> cancelReminderForDose(DoseLogModel dose) async {
    try {
      final date = _resolveDoseDate(dose, DateTime.now());
      final primaryId =
          generateNotificationId(dose.medicineId, dose.scheduledTime, date);
      final followupId = generateFollowupNotificationId(
        dose.medicineId,
        dose.scheduledTime,
        date,
      );
      await notificationsPlugin.cancel(id: primaryId);
      await notificationsPlugin.cancel(id: followupId);
      debugPrint(
        'Cancelled notification ids=($primaryId, $followupId) for dose=${dose.id}',
      );
    } catch (e) {
      debugPrint('ReminderScheduler.cancelReminderForDose error: $e');
    }
  }

  /// Restores the local reminder (and +15 min follow-up) for a specific dose if still in the future.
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
      if (scheduledDt == null) {
        return false;
      }

      final followupDt = scheduledDt.add(followupReminderDelay);
      final shouldSchedulePrimary = scheduledDt.isAfter(now);
      final shouldScheduleFollowup = followupDt.isAfter(now);
      if (!shouldSchedulePrimary && !shouldScheduleFollowup) {
        return false;
      }

      final scheduleMode = await _resolveScheduleMode();
      final primaryId = generateNotificationId(
        dose.medicineId,
        dose.scheduledTime,
        scheduledDt,
      );
      final followupId = generateFollowupNotificationId(
        dose.medicineId,
        dose.scheduledTime,
        scheduledDt,
      );

      final hasDoseLogId = dose.id.trim().isNotEmpty;
      final details = buildReminderNotificationDetails(
        hasDoseLogId: hasDoseLogId,
        languageCode: languageCode,
      );

      if (shouldSchedulePrimary) {
        final tzPrimaryDate = tz.TZDateTime(
          tz.local,
          scheduledDt.year,
          scheduledDt.month,
          scheduledDt.day,
          scheduledDt.hour,
          scheduledDt.minute,
          scheduledDt.second,
        );
        await notificationsPlugin.zonedSchedule(
          id: primaryId,
          title: buildReminderTitle(
            languageCode: languageCode,
            isFollowup: false,
          ),
          body: buildReminderBody(
            languageCode: languageCode,
            isFollowup: false,
          ),
          scheduledDate: tzPrimaryDate,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          payload: jsonEncode({
            'type': 'medicine_reminder',
            'medicine_id': dose.medicineId,
            if (hasDoseLogId) 'dose_log_id': dose.id.trim(),
            'primary_notification_id': primaryId,
            'followup_notification_id': followupId,
            'route': '/medicines',
          }),
        );
      }

      if (shouldScheduleFollowup) {
        final tzFollowupDate = tz.TZDateTime(
          tz.local,
          followupDt.year,
          followupDt.month,
          followupDt.day,
          followupDt.hour,
          followupDt.minute,
          followupDt.second,
        );
        await notificationsPlugin.zonedSchedule(
          id: followupId,
          title: buildReminderTitle(
            languageCode: languageCode,
            isFollowup: true,
          ),
          body: buildReminderBody(
            languageCode: languageCode,
            isFollowup: true,
          ),
          scheduledDate: tzFollowupDate,
          notificationDetails: details,
          androidScheduleMode: scheduleMode,
          payload: jsonEncode({
            'type': 'medicine_reminder_followup',
            'medicine_id': dose.medicineId,
            if (hasDoseLogId) 'dose_log_id': dose.id.trim(),
            'primary_notification_id': primaryId,
            'followup_notification_id': followupId,
            'route': '/medicines',
          }),
        );
      }

      debugPrint(
        'Restored notification ids=(primary:$shouldSchedulePrimary/$primaryId, followup:$shouldScheduleFollowup/$followupId) for dose=${dose.id}',
      );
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
