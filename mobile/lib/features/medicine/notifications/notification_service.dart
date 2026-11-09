import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  final FlutterLocalNotificationsPlugin plugin;
  static bool pendingMedicineTabNavigation = false;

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
  }

  /// Handles notification tap action: opens the Medicine tab (/medicines).
  static void handleNotificationTap(NotificationResponse response) {
    debugPrint('Local notification tapped: payload=${response.payload}');
    openMedicineTab();
  }

  /// Opens the Medicine tab using the root navigator context.
  static void openMedicineTab() {
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      try {
        GoRouter.of(context).go('/medicines');
      } catch (e) {
        debugPrint('Navigation to /medicines error: $e');
        pendingMedicineTabNavigation = true;
      }
    } else {
      pendingMedicineTabNavigation = true;
    }
  }

  /// Checks if the app was launched by tapping a notification and navigates to the Medicine tab.
  Future<bool> checkAppLaunchNotification() async {
    try {
      final details = await plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        debugPrint(
          'App launched via notification: ${details?.notificationResponse?.payload}',
        );
        pendingMedicineTabNavigation = true;
        openMedicineTab();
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

