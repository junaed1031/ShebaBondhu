import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';

Future<bool> handleBackgroundDosePrealert(
  RemoteMessage message, {
  NotificationService? notificationService,
  String? languageCode,
}) async {
  if (message.data['type'] != 'dose_prealert') {
    return false;
  }

  final title = message.notification?.title ??
      message.data['title'] as String? ??
      'Medicine Reminder';
  final body = message.notification?.body ??
      message.data['body'] as String? ??
      'Did you take your medicine?';
  final doseLogId = (message.data['dose_log_id'] as String?)?.trim();
  final payload = doseLogId != null && doseLogId.isNotEmpty
      ? '/medicines?openTakenDoseId=${Uri.encodeComponent(doseLogId)}'
      : '/medicines';

  final service = notificationService ?? NotificationService();
  await service.showMedicinePrealertNotification(
    title: title,
    body: body,
    payload: payload,
    languageCode: languageCode,
  );
  return true;
}

/// Handles push notification payload routing, foreground display, and tap actions.
class PushNotificationHandler {
  final NotificationService _notificationService;

  PushNotificationHandler({NotificationService? notificationService})
      : _notificationService = notificationService ?? NotificationService();

  /// Determines the route/screen to open when a push notification is tapped.
  /// Returns the target route string (e.g. `'/home'`, `'/guardian/patients/<id>'`, or `'/family'`),
  /// or `null` if ignored.
  static String? getRouteForPush({
    required Map<String, dynamic> data,
    required String? userRole,
  }) {
    final type = data['type'] as String?;
    if (type == 'emergency' ||
        type == 'triage_yellow' ||
        type == 'dose_confirmed' ||
        type == 'dose_taken_late') {
      if (userRole != 'guardian') {
        return null;
      }
      final patientId = (data['patient_id'] as String?)?.trim();
      if (patientId != null && patientId.isNotEmpty) {
        return '/guardian/patients/${Uri.encodeComponent(patientId)}';
      }
      return '/home';
    }

    if (type == 'missed_dose') {
      if (userRole != 'guardian') {
        // If the signed-in user is not a guardian, ignore these types
        return null;
      }
      // Opens the guardian Home screen
      return '/home';
    }

    if (type == 'dose_prealert') {
      if (userRole != 'patient') {
        return null;
      }
      final doseLogId = (data['dose_log_id'] as String?)?.trim();
      if (doseLogId != null && doseLogId.isNotEmpty) {
        return '/medicines?openTakenDoseId=${Uri.encodeComponent(doseLogId)}';
      }
      return '/medicines';
    }

    if (type == 'appointment') {
      final appointmentId = (data['appointment_id'] as String?)?.trim();
      if (userRole == 'patient') {
        if (appointmentId != null && appointmentId.isNotEmpty) {
          return '/appointments/${Uri.encodeComponent(appointmentId)}';
        }
        return '/appointments';
      }
      if (userRole == 'doctor') {
        if (appointmentId != null && appointmentId.isNotEmpty) {
          return '/doctor-home/appointments/${Uri.encodeComponent(appointmentId)}';
        }
        return '/home';
      }
      return null;
    }

    if (type == 'prescription') {
      final prescriptionId = (data['prescription_id'] as String?)?.trim();
      if (userRole == 'patient') {
        if (prescriptionId != null && prescriptionId.isNotEmpty) {
          return '/prescriptions/${Uri.encodeComponent(prescriptionId)}';
        }
        return '/prescriptions';
      }
      if (userRole == 'doctor') {
        if (prescriptionId != null && prescriptionId.isNotEmpty) {
          return '/doctor-home/prescriptions/${Uri.encodeComponent(prescriptionId)}';
        }
        return '/doctor-home/prescriptions';
      }
      return null;
    }

    // Default: family connection push types open the Family screen
    return '/family';
  }

  /// Handles foreground push notifications.
  /// Guardian alert types (`emergency`, `triage_yellow`, `missed_dose`, `dose_confirmed`,
  /// `dose_taken_late`) show a local notification on the high-importance 'alerts' channel.
  /// `dose_prealert` for patients shows a local notification on the medicine channel.
  Future<bool> handleForegroundMessage({
    required RemoteMessage message,
    required String? userRole,
    String? languageCode,
    void Function(String route, String title, String body)? onShowBanner,
    VoidCallback? onRefresh,
  }) async {
    final type = message.data['type'] as String?;
    final title = message.notification?.title ??
        message.data['title'] as String? ??
        'ShebaBondhu';
    final body =
        message.notification?.body ?? message.data['body'] as String? ?? '';

    if (type == 'emergency' ||
        type == 'triage_yellow' ||
        type == 'dose_confirmed' ||
        type == 'dose_taken_late') {
      if (userRole != 'guardian') {
        debugPrint('Ignoring $type push because user is not a guardian');
        return false;
      }

      final route = getRouteForPush(
            data: message.data,
            userRole: userRole,
          ) ??
          '/home';

      await _notificationService.showAlertNotification(
        title: title,
        body: body,
        payload: route,
      );

      onShowBanner?.call(route, title, body);
      onRefresh?.call();
      return true;
    }

    if (type == 'missed_dose') {
      if (userRole != 'guardian') {
        debugPrint('Ignoring $type push because user is not a guardian');
        return false;
      }

      await _notificationService.showAlertNotification(
        title: title,
        body: body,
        payload: type,
      );

      onShowBanner?.call('/home', title, body);
      onRefresh?.call();
      return true;
    }

    if (type == 'dose_prealert') {
      if (userRole != 'patient') {
        debugPrint('Ignoring $type push because user is not a patient');
        return false;
      }

      final route = getRouteForPush(
            data: message.data,
            userRole: userRole,
          ) ??
          '/medicines';

      await _notificationService.showMedicinePrealertNotification(
        title: title,
        body: body,
        payload: route,
        languageCode: languageCode,
      );

      onShowBanner?.call(route, title, body);
      onRefresh?.call();
      return true;
    }

    if (type == 'appointment' || type == 'prescription') {
      if (userRole != 'patient' && userRole != 'doctor') {
        debugPrint('Ignoring $type push for role: $userRole');
        return false;
      }

      final route = getRouteForPush(
            data: message.data,
            userRole: userRole,
          ) ??
          (userRole == 'doctor'
              ? (type == 'appointment'
                  ? '/home'
                  : '/doctor-home/prescriptions')
              : (type == 'appointment' ? '/appointments' : '/prescriptions'));

      await _notificationService.showAlertNotification(
        title: title,
        body: body,
        payload: route,
      );

      onShowBanner?.call(route, title, body);
      onRefresh?.call();
      return true;
    }

    // Existing family notifications
    await _notificationService.showFamilyNotification(
      title: title,
      body: body,
      payload: 'family',
    );

    onShowBanner?.call('/family', title, body);
    onRefresh?.call();
    return true;
  }

  /// Handles tapping a notification from background or terminated states.
  /// Returns true if handled/navigated, false if ignored.
  bool handleNotificationTap({
    required RemoteMessage message,
    required String? userRole,
    required void Function(String route) navigate,
    VoidCallback? onRefresh,
  }) {
    final route = getRouteForPush(
      data: message.data,
      userRole: userRole,
    );

    if (route == null) {
      debugPrint(
        'Ignoring push tap because user is not authorized (role: $userRole, type: ${message.data['type']})',
      );
      return false;
    }

    navigate(route);
    onRefresh?.call();
    return true;
  }
}

/// Provider for PushNotificationHandler instance.
final pushNotificationHandlerProvider = Provider<PushNotificationHandler>((ref) {
  final notificationService = ref.watch(notificationServiceProvider);
  return PushNotificationHandler(notificationService: notificationService);
});
