import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  final FlutterLocalNotificationsPlugin plugin;
  static bool pendingMedicineTabNavigation = false;
  static String? pendingTakenDoseId;
  static bool pendingFamilyTabNavigation = false;
  static bool pendingHomeTabNavigation = false;
  static String? pendingPatientDashboardRoute;

  static const String medicineChannelId = 'medicine_reminders';
  static const String medicineChannelName = 'Medicine Reminders';
  static const String medicineChannelDescription =
      'Notifications for scheduled medicine doses';

  static const String familyChannelId = 'family';
  static const String familyChannelName = 'Family Notifications';
  static const String familyChannelDescription =
      'Notifications for family and guardian updates';

  static const String alertsChannelId = 'alerts';
  static const String alertsChannelName = 'Alerts';
  static const String alertsChannelDescription =
      'Notifications for missed doses and urgent health updates';

  NotificationService({FlutterLocalNotificationsPlugin? plugin})
      : plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Initialise timezones and set default local timezone to Asia/Dhaka.
  static void initializeTimezones() {
    try {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
    } catch (e) {
      debugPrint('Timezone initialization notice: $e');
    }
  }

  /// Initialise local notifications plugin with platform settings and click listeners.
  Future<void> initialize({
    void Function(NotificationResponse)? onNotificationResponse,
  }) async {
    initializeTimezones();

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    await plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse:
          onNotificationResponse ?? handleNotificationTap,
    );

    try {
      final androidPlugin = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          medicineChannelId,
          medicineChannelName,
          description: medicineChannelDescription,
          importance: Importance.max,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          familyChannelId,
          familyChannelName,
          description: familyChannelDescription,
          importance: Importance.max,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          alertsChannelId,
          alertsChannelName,
          description: alertsChannelDescription,
          importance: Importance.max,
        ),
      );
    } catch (e) {
      debugPrint('Error creating notification channels: $e');
    }
  }

  static String? _extractOpenTakenDoseId(String payload) {
    final uri = Uri.tryParse(payload);
    final doseId = uri?.queryParameters['openTakenDoseId']?.trim();
    if (doseId != null && doseId.isNotEmpty) {
      return doseId;
    }
    return null;
  }

  /// Handles notification tap action: dispatches based on payload.
  static void handleNotificationTap(NotificationResponse response) {
    debugPrint('Local notification tapped: payload=${response.payload}');
    final payload = response.payload;
    if (payload != null && payload.startsWith('/guardian/patients/')) {
      openPatientDashboard(payload);
    } else if (payload != null && payload.startsWith('/medicines')) {
      openMedicineTab(doseLogId: _extractOpenTakenDoseId(payload));
    } else if (payload == 'family') {
      openFamilyTab();
    } else if (payload == 'alerts' ||
        payload == 'missed_dose' ||
        payload == 'dose_confirmed' ||
        payload == 'dose_taken_late' ||
        payload == 'emergency' ||
        payload == 'triage_yellow' ||
        payload == 'home') {
      openHomeScreen();
    } else {
      openMedicineTab();
    }
  }

  /// Opens a specific guardian patient dashboard using the root navigator context.
  static void openPatientDashboard(String route) {
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      try {
        final router = GoRouter.of(context);
        final currentPath =
            router.routerDelegate.currentConfiguration.uri.path;
        if (currentPath != route) {
          router.push(route);
        }
      } catch (e) {
        debugPrint('Navigation to $route error: $e');
        pendingPatientDashboardRoute = route;
      }
    } else {
      pendingPatientDashboardRoute = route;
    }
  }

  /// Opens the Guardian Home screen using the root navigator context.
  static void openHomeScreen() {
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      try {
        GoRouter.of(context).go('/home');
      } catch (e) {
        debugPrint('Navigation to /home error: $e');
        pendingHomeTabNavigation = true;
      }
    } else {
      pendingHomeTabNavigation = true;
    }
  }

  /// Opens the Medicine tab using the root navigator context.
  static void openMedicineTab({String? doseLogId}) {
    final trimmedDoseId = doseLogId?.trim();
    final route = trimmedDoseId != null && trimmedDoseId.isNotEmpty
        ? '/medicines?openTakenDoseId=${Uri.encodeComponent(trimmedDoseId)}'
        : '/medicines';
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      if (trimmedDoseId != null && trimmedDoseId.isNotEmpty) {
        try {
          ProviderScope.containerOf(context, listen: false)
              .read(pendingTakenSheetDoseIdProvider.notifier)
              .setPending(trimmedDoseId);
        } catch (_) {}
      }
      try {
        GoRouter.of(context).go(route);
      } catch (e) {
        debugPrint('Navigation to $route error: $e');
        pendingMedicineTabNavigation = true;
        if (trimmedDoseId != null && trimmedDoseId.isNotEmpty) {
          pendingTakenDoseId = trimmedDoseId;
        }
      }
    } else {
      pendingMedicineTabNavigation = true;
      if (trimmedDoseId != null && trimmedDoseId.isNotEmpty) {
        pendingTakenDoseId = trimmedDoseId;
      }
    }
  }

  /// Opens the Family tab using the root navigator context.
  static void openFamilyTab() {
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      try {
        GoRouter.of(context).go('/family');
      } catch (e) {
        debugPrint('Navigation to /family error: $e');
        pendingFamilyTabNavigation = true;
      }
    } else {
      pendingFamilyTabNavigation = true;
    }
  }

  /// Displays a local notification on the dedicated 'family' channel for foreground messages.
  Future<void> showFamilyNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      familyChannelId,
      familyChannelName,
      channelDescription: familyChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const darwinDetails = DarwinNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    try {
      await plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload ?? 'family',
      );
    } catch (e) {
      debugPrint('Error showing family notification: $e');
    }
  }

  /// Displays a local notification on the high-importance 'alerts' channel for foreground messages.
  Future<void> showAlertNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      alertsChannelId,
      alertsChannelName,
      channelDescription: alertsChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const darwinDetails = DarwinNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    try {
      await plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload ?? 'alerts',
      );
    } catch (e) {
      debugPrint('Error showing alert notification: $e');
    }
  }

  /// Displays a local notification for patient dose pre-alert nudges.
  Future<void> showMedicinePrealertNotification({
    required String title,
    required String body,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      medicineChannelId,
      medicineChannelName,
      channelDescription: medicineChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );
    const darwinDetails = DarwinNotificationDetails();
    const details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    final id = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    try {
      await plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: payload ?? '/medicines',
      );
    } catch (e) {
      debugPrint('Error showing medicine pre-alert notification: $e');
    }
  }

  /// Checks if the app was launched by tapping a notification.
  Future<bool> checkAppLaunchNotification() async {
    try {
      final details = await plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        final payload = details?.notificationResponse?.payload;
        debugPrint(
          'App launched via notification: $payload',
        );
        if (payload != null && payload.startsWith('/guardian/patients/')) {
          pendingPatientDashboardRoute = payload;
          openPatientDashboard(payload);
        } else if (payload != null && payload.startsWith('/medicines')) {
          final doseId = _extractOpenTakenDoseId(payload);
          pendingMedicineTabNavigation = true;
          pendingTakenDoseId = doseId;
          openMedicineTab(doseLogId: doseId);
        } else if (payload == 'family') {
          pendingFamilyTabNavigation = true;
          openFamilyTab();
        } else if (payload == 'alerts' ||
            payload == 'missed_dose' ||
            payload == 'dose_confirmed' ||
            payload == 'dose_taken_late' ||
            payload == 'emergency' ||
            payload == 'triage_yellow' ||
            payload == 'home') {
          pendingHomeTabNavigation = true;
          openHomeScreen();
        } else {
          pendingMedicineTabNavigation = true;
          openMedicineTab();
        }
        return true;
      }
    } catch (e) {
      debugPrint('checkAppLaunchNotification error: $e');
    }
    return false;
  }

  /// Asks POST_NOTIFICATIONS permission on Android 13+ (API 33+) or alert/sound/badge on iOS.
  Future<bool> requestPermissions() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final granted =
            await androidPlugin?.requestNotificationsPermission() ?? false;
        return granted;
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
        return granted;
      }
    } catch (e) {
      debugPrint('requestPermissions error: $e');
    }
    return true;
  }
}

/// Provider for FlutterLocalNotificationsPlugin instance.
final flutterLocalNotificationsPluginProvider =
    Provider<FlutterLocalNotificationsPlugin>((ref) {
  return FlutterLocalNotificationsPlugin();
});

/// Provider for NotificationService instance.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final plugin = ref.watch(flutterLocalNotificationsPluginProvider);
  return NotificationService(plugin: plugin);
});

