import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/config/app_config.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/firebase_options.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  await handleBackgroundTakenAction(response);
}

String buildTakenActionLabel({String? languageCode}) {
  if (languageCode == 'bn') {
    return 'খেয়েছি';
  }
  return 'Taken';
}

List<AndroidNotificationAction> buildMedicineNotificationActions({
  required bool hasDoseLogId,
  String? languageCode,
}) {
  final label = buildTakenActionLabel(languageCode: languageCode);
  if (hasDoseLogId) {
    return <AndroidNotificationAction>[
      AndroidNotificationAction(
        NotificationService.takenActionId,
        label,
        showsUserInterface: false,
        cancelNotification: false,
      ),
    ];
  }
  return <AndroidNotificationAction>[
    AndroidNotificationAction(
      NotificationService.openAppActionId,
      label,
      showsUserInterface: true,
      cancelNotification: true,
    ),
  ];
}

int generatePrealertNotificationId(String? doseLogId) {
  final trimmed = doseLogId?.trim() ?? '';
  if (trimmed.isEmpty) {
    return (DateTime.now().millisecondsSinceEpoch ~/ 1000) & 0x7FFFFFFF;
  }
  final key = 'dose_prealert#$trimmed';
  var hash = 0x811c9dc5;
  for (var i = 0; i < key.length; i++) {
    hash ^= key.codeUnitAt(i);
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}

String? extractDoseLogIdFromPayload(String? payload) {
  if (payload == null) return null;
  final trimmed = payload.trim();
  if (trimmed.isEmpty) return null;

  if (trimmed.startsWith('{')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final doseId = decoded['dose_log_id']?.toString().trim();
        if (doseId != null && doseId.isNotEmpty) {
          return doseId;
        }
      }
    } catch (_) {}
    return null;
  }

  final uri = Uri.tryParse(trimmed);
  final doseId = uri?.queryParameters['openTakenDoseId']?.trim();
  if (doseId != null && doseId.isNotEmpty) {
    return doseId;
  }
  return null;
}

final RegExp _deterministicDoseLogIdPattern = RegExp(
  r'^(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})_(.+)$',
);

List<int> extractRelatedReminderNotificationIds(String? payload) {
  final ids = <int>{};
  if (payload == null || payload.trim().isEmpty) {
    return const <int>[];
  }

  final trimmed = payload.trim();
  if (trimmed.startsWith('{')) {
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final primaryId = decoded['primary_notification_id'];
        if (primaryId is int) {
          ids.add(primaryId);
        }
        final followupId = decoded['followup_notification_id'];
        if (followupId is int) {
          ids.add(followupId);
        }
      }
    } catch (_) {}
  }

  final doseLogId = extractDoseLogIdFromPayload(trimmed);
  if (doseLogId != null) {
    final match = _deterministicDoseLogIdPattern.firstMatch(doseLogId);
    if (match != null) {
      final year = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      final day = int.tryParse(match.group(3)!);
      final hour = match.group(4)!;
      final minute = match.group(5)!;
      final medicineId = match.group(6)!;
      if (year != null && month != null && day != null && medicineId.isNotEmpty) {
        final date = DateTime(year, month, day);
        final timeStr = '$hour:$minute';
        ids.add(generateNotificationId(medicineId, timeStr, date));
        ids.add(generateFollowupNotificationId(medicineId, timeStr, date));
      }
    }
  }

  return ids.toList();
}

Future<void> _defaultInitializeFirebase() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
}

Future<String?> _defaultGetFreshIdToken() async {
  final auth = FirebaseAuth.instance;
  final user = auth.currentUser ??
      await auth.authStateChanges().first.timeout(
            const Duration(seconds: 3),
            onTimeout: () => null,
          );
  if (user == null) {
    return null;
  }
  return await user.getIdToken(true);
}

String? _extractApiErrorCode(dynamic responseData) {
  if (responseData is Map) {
    final error = responseData['error'];
    if (error is Map) {
      final code = error['code'];
      if (code != null) {
        return code.toString();
      }
    }
  }
  return null;
}

/// Handles the background "Taken" notification action.
/// Returns `true` only if `POST /medicines/doses` succeeds and notifications are cancelled.
Future<bool> handleBackgroundTakenAction(
  NotificationResponse response, {
  Future<void> Function()? initializeFirebase,
  Future<String?> Function()? getFreshIdToken,
  Dio? dio,
  FlutterLocalNotificationsPlugin? plugin,
  DateTime Function()? nowProvider,
}) async {
  if (response.actionId != NotificationService.takenActionId) {
    return false;
  }

  final doseLogId = extractDoseLogIdFromPayload(response.payload);
  if (doseLogId == null || doseLogId.isEmpty) {
    debugPrint(
      'Background Taken action: missing dose_log_id; leaving notification',
    );
    return false;
  }

  try {
    await (initializeFirebase ?? _defaultInitializeFirebase)();
  } catch (e) {
    debugPrint(
      'Background Taken action: Firebase init failed (${e.runtimeType}); leaving notification',
    );
    return false;
  }

  String? idToken;
  try {
    idToken = await (getFreshIdToken ?? _defaultGetFreshIdToken)();
  } catch (e) {
    debugPrint(
      'Background Taken action: token retrieval failed (${e.runtimeType}); leaving notification',
    );
    return false;
  }

  if (idToken == null || idToken.isEmpty) {
    debugPrint(
      'Background Taken action: no signed-in user or token; leaving notification',
    );
    return false;
  }

  final httpClient = dio ??
      Dio(
        BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );

  try {
    final takenAtIso = formatDoseIsoTimestamp(
      (nowProvider ?? nowDhakaWallClock)(),
    );
    final res = await httpClient.post<dynamic>(
      '/medicines/doses',
      data: <String, dynamic>{
        'dose_log_id': doseLogId,
        'taken_at': takenAtIso,
      },
      options: Options(
        headers: <String, dynamic>{
          'Authorization': 'Bearer $idToken',
        },
      ),
    );

    final statusCode = res.statusCode;
    if (statusCode == null || statusCode < 200 || statusCode >= 300) {
      final errorCode = _extractApiErrorCode(res.data);
      debugPrint(
        'Background Taken action failed (status=$statusCode, code=$errorCode); leaving notification',
      );
      return false;
    }
  } on DioException catch (e) {
    final statusCode = e.response?.statusCode;
    final errorCode = _extractApiErrorCode(e.response?.data);
    debugPrint(
      'Background Taken action failed (type=${e.type.name}, status=$statusCode, code=$errorCode); leaving notification',
    );
    return false;
  } catch (e) {
    debugPrint(
      'Background Taken action failed (${e.runtimeType}); leaving notification',
    );
    return false;
  }

  final idsToCancel = <int>{
    if (response.id != null) response.id!,
    ...extractRelatedReminderNotificationIds(response.payload),
  };
  final localPlugin = plugin ?? FlutterLocalNotificationsPlugin();
  for (final id in idsToCancel) {
    try {
      await localPlugin.cancel(id: id);
    } catch (e) {
      debugPrint(
        'Background Taken action: cancel failed for id=$id (${e.runtimeType})',
      );
    }
  }
  debugPrint('Background Taken action succeeded; cancelled notification(s)');
  return true;
}

class NotificationService {
  final FlutterLocalNotificationsPlugin plugin;
  static bool pendingMedicineTabNavigation = false;
  static String? pendingTakenDoseId;
  static bool pendingFamilyTabNavigation = false;
  static bool pendingHomeTabNavigation = false;
  static String? pendingPatientDashboardRoute;
  static String? pendingDetailRoute;

  static const String takenActionId = 'mark_taken';
  static const String openAppActionId = 'open_app_taken';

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
    void Function(NotificationResponse)? onBackgroundNotificationResponse,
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
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationResponse ?? notificationTapBackground,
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

  /// Handles notification tap action: dispatches based on payload.
  static void handleNotificationTap(NotificationResponse response) {
    debugPrint('Local notification tapped: payload=${response.payload}');
    final payload = response.payload;
    if (payload != null && payload.startsWith('/guardian/patients/')) {
      openPatientDashboard(payload);
    } else if (payload != null &&
        (payload.startsWith('/appointments') ||
            payload.startsWith('/prescriptions') ||
            payload.startsWith('/doctor-home/'))) {
      openDetailRoute(payload);
    } else if (payload != null && payload.startsWith('/medicines')) {
      openMedicineTab(doseLogId: extractDoseLogIdFromPayload(payload));
    } else if (payload != null && payload.trimLeft().startsWith('{')) {
      openMedicineTab(doseLogId: extractDoseLogIdFromPayload(payload));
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

  /// Opens a patient detail route (e.g. appointment or prescription) using the root navigator context.
  static void openDetailRoute(String route) {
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
        pendingDetailRoute = route;
      }
    } else {
      pendingDetailRoute = route;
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
    String? languageCode,
    int? notificationId,
  }) async {
    final doseLogId = extractDoseLogIdFromPayload(payload);
    final actions = buildMedicineNotificationActions(
      hasDoseLogId: doseLogId != null && doseLogId.isNotEmpty,
      languageCode: languageCode,
    );
    final androidDetails = AndroidNotificationDetails(
      medicineChannelId,
      medicineChannelName,
      channelDescription: medicineChannelDescription,
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      actions: actions,
    );
    const darwinDetails = DarwinNotificationDetails();
    final details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    final id = notificationId ?? generatePrealertNotificationId(doseLogId);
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
        } else if (payload != null &&
            (payload.startsWith('/appointments') ||
                payload.startsWith('/prescriptions') ||
                payload.startsWith('/doctor-home/'))) {
          pendingDetailRoute = payload;
          openDetailRoute(payload);
        } else if (payload != null &&
            (payload.startsWith('/medicines') ||
                payload.trimLeft().startsWith('{'))) {
          final doseId = extractDoseLogIdFromPayload(payload);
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

