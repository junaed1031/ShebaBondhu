import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/push_notification_handler.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';

class MainNavigationScaffold extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainNavigationScaffold({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<MainNavigationScaffold> createState() =>
      _MainNavigationScaffoldState();
}

class _MainNavigationScaffoldState
    extends ConsumerState<MainNavigationScaffold>
    with WidgetsBindingObserver {
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _messageOpenedSub;
  StreamSubscription<String>? _tokenRefreshSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupPushNotifications();

    if (NotificationService.pendingFamilyTabNavigation) {
      NotificationService.pendingFamilyTabNavigation = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.openFamilyTab();
      });
    } else if (NotificationService.pendingMedicineTabNavigation) {
      NotificationService.pendingMedicineTabNavigation = false;
      final doseId = NotificationService.pendingTakenDoseId;
      NotificationService.pendingTakenDoseId = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.openMedicineTab(doseLogId: doseId);
      });
    } else if (NotificationService.pendingHomeTabNavigation) {
      NotificationService.pendingHomeTabNavigation = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.openHomeScreen();
      });
    } else if (NotificationService.pendingPatientDashboardRoute != null) {
      final route = NotificationService.pendingPatientDashboardRoute!;
      NotificationService.pendingPatientDashboardRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.openPatientDashboard(route);
      });
    } else if (NotificationService.pendingDetailRoute != null) {
      final route = NotificationService.pendingDetailRoute!;
      NotificationService.pendingDetailRoute = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        NotificationService.openDetailRoute(route);
      });
    }
  }

  void _navigateFromPushRoute(String route) {
    if (route.startsWith('/guardian/patients/')) {
      NotificationService.openPatientDashboard(route);
    } else if (route.startsWith('/appointments') ||
        route.startsWith('/prescriptions') ||
        route.startsWith('/doctor-home/')) {
      NotificationService.openDetailRoute(route);
    } else if (route.startsWith('/medicines')) {
      final doseId = Uri.tryParse(route)?.queryParameters['openTakenDoseId'];
      if (doseId != null && doseId.isNotEmpty) {
        ref.read(pendingTakenSheetDoseIdProvider.notifier).setPending(doseId);
      }
      NotificationService.openMedicineTab(doseLogId: doseId);
    } else if (route == '/home') {
      NotificationService.openHomeScreen();
    } else {
      NotificationService.openFamilyTab();
    }
  }

  void _setupPushNotifications() {
    try {
      final pushHandler = ref.read(pushNotificationHandlerProvider);

      // 1. Terminated app launch by notification tap
      FirebaseMessaging.instance
          .getInitialMessage()
          .then((RemoteMessage? message) {
        if (message != null) {
          debugPrint('FCM getInitialMessage tapped: ${message.messageId}');
          final role = ref.read(sessionProvider).userProfile?.role;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            pushHandler.handleNotificationTap(
              message: message,
              userRole: role,
              navigate: _navigateFromPushRoute,
              onRefresh: () {
                if (role == 'guardian') {
                  ref.read(patientListProvider.notifier).refresh();
                  ref.read(guardianPushRefreshProvider.notifier).trigger();
                } else if (role == 'doctor') {
                  ref.invalidate(appointmentListProvider);
                  ref.invalidate(prescriptionListProvider);
                } else {
                  ref.read(guardianListProvider.notifier).refresh();
                  ref.invalidate(appointmentListProvider);
                  ref.invalidate(prescriptionListProvider);
                }
              },
            );
          });
        }
      });

      // 2. Foreground FCM messages
      _foregroundMessageSub =
          FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        debugPrint('FCM onMessage (foreground): ${message.messageId}');
        final profile = ref.read(sessionProvider).userProfile;
        final role = profile?.role;

        await pushHandler.handleForegroundMessage(
          message: message,
          userRole: role,
          languageCode: profile?.language,
          onShowBanner: (route, title, body) {
            if (mounted) {
              final l10n = AppLocalizations.of(context);
              final actionLabel = route.startsWith('/guardian/patients/')
                  ? (l10n?.viewPatientDashboardAction ?? 'View')
                  : (route.startsWith('/appointments') ||
                          route.startsWith('/prescriptions') ||
                          route.startsWith('/doctor-home/'))
                      ? (l10n?.viewAction ?? 'View')
                      : route.startsWith('/medicines')
                          ? (l10n?.navMedicine ?? 'Medicine')
                          : route == '/home'
                              ? (l10n?.navHome ?? 'Home')
                              : (l10n?.navFamily ?? 'Family');
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    body.isNotEmpty ? '$title: $body' : title,
                  ),
                  action: SnackBarAction(
                    label: actionLabel,
                    onPressed: () => _navigateFromPushRoute(route),
                  ),
                  duration: const Duration(seconds: 4),
                ),
              );
            }
          },
          onRefresh: () {
            if (role == 'guardian') {
              ref.read(patientListProvider.notifier).refresh();
              ref.read(guardianPushRefreshProvider.notifier).trigger();
            } else if (role == 'doctor') {
              ref.invalidate(appointmentListProvider);
              ref.invalidate(prescriptionListProvider);
            } else {
              ref.read(guardianListProvider.notifier).refresh();
              ref.invalidate(appointmentListProvider);
              ref.invalidate(prescriptionListProvider);
            }
          },
        );
      });

      // 3. Background FCM notification tap
      _messageOpenedSub = FirebaseMessaging.onMessageOpenedApp
          .listen((RemoteMessage message) {
        debugPrint('FCM onMessageOpenedApp tapped: ${message.messageId}');
        final role = ref.read(sessionProvider).userProfile?.role;
        pushHandler.handleNotificationTap(
          message: message,
          userRole: role,
          navigate: _navigateFromPushRoute,
          onRefresh: () {
            if (role == 'guardian') {
              ref.read(patientListProvider.notifier).refresh();
              ref.read(guardianPushRefreshProvider.notifier).trigger();
            } else if (role == 'doctor') {
              ref.invalidate(appointmentListProvider);
              ref.invalidate(prescriptionListProvider);
            } else {
              ref.read(guardianListProvider.notifier).refresh();
              ref.invalidate(appointmentListProvider);
              ref.invalidate(prescriptionListProvider);
            }
          },
        );
      });

      // 4. Token refresh listener
      _tokenRefreshSub =
          // ignore: deprecated_member_use
          FirebaseMessaging.instance.onTokenRefresh.listen((String newToken) async {
        debugPrint('FCM onTokenRefresh: $newToken');
        final user = ref.read(sessionProvider).firebaseUser;
        if (user != null && newToken.isNotEmpty) {
          final platform = defaultTargetPlatform == TargetPlatform.android
              ? 'android'
              : defaultTargetPlatform == TargetPlatform.iOS
                  ? 'ios'
                  : 'web';
          try {
            await ref.read(authRepositoryProvider).updateFcmToken(
                  token: newToken,
                  deviceId: user.uid,
                  platform: platform,
                );
          } catch (e) {
            debugPrint('Error updating refreshed FCM token: $e');
          }
        }
      });
    } catch (e) {
      debugPrint('Error setting up push notifications: $e');
    }
  }

  @override
  void dispose() {
    _foregroundMessageSub?.cancel();
    _messageOpenedSub?.cancel();
    _tokenRefreshSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final role = ref.read(sessionProvider).userProfile?.role;
      if (role == 'guardian') {
        ref.read(patientListProvider.notifier).refresh();
      } else if (role == 'doctor') {
        ref.invalidate(appointmentListProvider);
        ref.invalidate(prescriptionListProvider);
      } else {
        ref.read(todayDosesProvider.notifier).refresh();
        ref.read(weeklyAdherenceProvider.notifier).refresh();
        ref.read(healthSnapshotProvider.notifier).refresh();
        ref.read(guardianListProvider.notifier).refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final session = ref.watch(sessionProvider);
    final role = session.userProfile?.role;
    final isGuardian = role == 'guardian';
    final isDoctor = role == 'doctor';

    final int selectedIndex;
    final List<NavigationDestination> destinations;

    if (isGuardian) {
      // Guardian sees only 2 tabs: Home (branch 0) and Family (branch 4)
      selectedIndex = widget.navigationShell.currentIndex == 4 ? 1 : 0;
      destinations = [
        NavigationDestination(
          key: const Key('nav_destination_home'),
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: l10n.navHome,
        ),
        NavigationDestination(
          key: const Key('nav_destination_family'),
          icon: const Icon(Icons.people_outline_rounded),
          selectedIcon: const Icon(Icons.people_rounded),
          label: l10n.navFamily,
        ),
      ];
    } else if (isDoctor) {
      // Doctor sees only 2 tabs: Home (branch 0) and Profile (branch 5)
      selectedIndex = widget.navigationShell.currentIndex == 5 ? 1 : 0;
      destinations = [
        NavigationDestination(
          key: const Key('nav_destination_home'),
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: l10n.navHome,
        ),
        NavigationDestination(
          key: const Key('nav_destination_profile'),
          icon: const Icon(Icons.person_outline_rounded),
          selectedIcon: const Icon(Icons.person_rounded),
          label: l10n.navProfile,
        ),
      ];
    } else {
      // Patient (default) sees all 5 tabs
      selectedIndex = widget.navigationShell.currentIndex;
      destinations = [
        NavigationDestination(
          key: const Key('nav_destination_home'),
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: l10n.navHome,
        ),
        NavigationDestination(
          key: const Key('nav_destination_sheba_ai'),
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          selectedIcon: const Icon(Icons.chat_bubble_rounded),
          label: l10n.navShebaAi,
        ),
        NavigationDestination(
          key: const Key('nav_destination_medicine'),
          icon: const Icon(Icons.medication_outlined),
          selectedIcon: const Icon(Icons.medication_rounded),
          label: l10n.navMedicine,
        ),
        NavigationDestination(
          key: const Key('nav_destination_doctor'),
          icon: const Icon(Icons.medical_services_outlined),
          selectedIcon: const Icon(Icons.medical_services_rounded),
          label: l10n.navDoctor,
        ),
        NavigationDestination(
          key: const Key('nav_destination_family'),
          icon: const Icon(Icons.people_outline_rounded),
          selectedIcon: const Icon(Icons.people_rounded),
          label: l10n.navFamily,
        ),
      ];
    }

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(
                alpha: isDark ? 0.5 : 0.85,
              ),
            ),
          ),
        ),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.2,
          child: NavigationBar(
            key: const Key('main_bottom_nav_bar'),
            selectedIndex: selectedIndex,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            onDestinationSelected: (index) {
              if (isGuardian) {
                // Index 0 -> Branch 0 (Home), Index 1 -> Branch 4 (Family)
                final targetBranch = (index == 1) ? 4 : 0;
                widget.navigationShell.goBranch(
                  targetBranch,
                  initialLocation:
                      targetBranch == widget.navigationShell.currentIndex,
                );
              } else if (isDoctor) {
                // Index 0 -> Branch 0 (Home), Index 1 -> Branch 5 (Profile)
                final targetBranch = (index == 1) ? 5 : 0;
                widget.navigationShell.goBranch(
                  targetBranch,
                  initialLocation:
                      targetBranch == widget.navigationShell.currentIndex,
                );
              } else {
                widget.navigationShell.goBranch(
                  index,
                  initialLocation: index == widget.navigationShell.currentIndex,
                );
              }
            },
            destinations: destinations,
          ),
        ),
      ),
    );
  }
}
