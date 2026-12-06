import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheba_bondhu/core/config/app_config.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/theme/theme_mode_provider.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_settings_provider.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/push_notification_handler.dart';
import 'package:sheba_bondhu/firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {}
  debugPrint('FCM background message received: ${message.messageId}');
  if (message.data['type'] == 'dose_prealert') {
    try {
      await handleBackgroundDosePrealert(message);
    } catch (e) {
      debugPrint('FCM background dose_prealert error: $e');
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('API_BASE_URL: ${AppConfig.apiBaseUrl}');

  NotificationService.initializeTimezones();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('Firebase initialization notice: $e');
  }

  try {
    final notificationService = NotificationService();
    await notificationService.initialize();
    await notificationService.requestPermissions();
    await notificationService.checkAppLaunchNotification();
  } catch (e) {
    debugPrint('Local notifications initialization notice: $e');
  }

  ThemeMode initialThemeMode = ThemeMode.system;
  bool initialVoiceAutoSend = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    initialThemeMode = themeModeFromStorage(prefs.getString(kThemeModePrefsKey));
    initialVoiceAutoSend = prefs.getBool(kVoiceAutoSendPrefsKey) ?? true;
  } catch (e) {
    debugPrint('Theme mode preference load notice: $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(initialThemeMode),
        initialVoiceAutoSendProvider.overrideWithValue(initialVoiceAutoSend),
      ],
      child: const ShebaBondhuApp(),
    ),
  );
}

class ShebaBondhuApp extends ConsumerWidget {
  const ShebaBondhuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    final profileLanguage = ref.watch(
      sessionProvider.select((s) => s.userProfile?.language),
    );
    final activeLocale =
        profileLanguage == 'en' ? const Locale('en') : const Locale('bn');

    return MaterialApp.router(
      title: 'ShebaBondhu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: activeLocale,
    );
  }
}
