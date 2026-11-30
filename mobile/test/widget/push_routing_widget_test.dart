import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_repository.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/push_notification_handler.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

class FakeWidgetMedicineRepo extends MedicineRepository {
  FakeWidgetMedicineRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async => [];

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    return const TodayDosesResponseModel(
      date: '2026-10-22',
      doses: [],
      summary: DoseSummaryModel(
        total: 0,
        taken: 0,
        missed: 0,
        pending: 0,
        due: 0,
        adherencePct: 100,
        adherenceStatus: 'green',
      ),
    );
  }
}

class FakeWidgetGuardianRepo extends GuardianRepository {
  final List<GuardianLinkItemModel> patients;

  FakeWidgetGuardianRepo({this.patients = const []})
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyPatients() async => patients;

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async => [];
}

class FakeWidgetGuardianDashboardRepo extends GuardianDashboardRepository {
  FakeWidgetGuardianDashboardRepo()
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<GuardianPatientStatusModel> getPatientStatus(String patientId) async {
    return const GuardianPatientStatusModel(
      patientName: 'Abdul Alim',
      today: GuardianTodayStatusModel(
        adherenceStatus: 'green',
        adherencePct: 100,
        totalDoses: 0,
        takenDoses: 0,
        missedDoses: 0,
        pendingDoses: 0,
        doses: [],
      ),
      weeklyAdherence: [],
    );
  }

  @override
  Future<ReadingListResponseModel> getPatientReadings({
    required String patientId,
    required String type,
    int days = 7,
  }) async {
    return const ReadingListResponseModel(readings: [], trend: null);
  }

  @override
  Future<GuardianAlertsResponseModel> getPatientAlerts({
    required String patientId,
    int limit = 20,
    String? cursor,
  }) async {
    return const GuardianAlertsResponseModel(alerts: [], nextCursor: null);
  }
}

class FakeAuthUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;

  FakeAuthUser({required this.uid, this.email});

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class FakeGuardianSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeAuthUser(uid: 'guardian-user-1', email: 'guardian@test.com'),
      const UserModel(
        uid: 'guardian-user-1',
        name: 'Sajid Guardian',
        role: 'guardian',
        consentGiven: true,
      ),
    );
  }
}

class FakePatientSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeAuthUser(uid: 'patient-user-1', email: 'patient@test.com'),
      const UserModel(
        uid: 'patient-user-1',
        name: 'Rahela Patient',
        role: 'patient',
        consentGiven: true,
      ),
    );
  }
}

void main() {
  group('Push Routing Widget Tests', () {
    testWidgets(
        'guardian on Family screen tapping missed_dose push routes to Home screen with connected patients',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeGuardianRepo = FakeWidgetGuardianRepo(
        patients: [
          const GuardianLinkItemModel(
            id: 'link-p1',
            name: 'Abdul Alim',
            status: 'active',
            createdAt: '2026-10-22T10:00:00+06:00',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeWidgetMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(fakeGuardianRepo),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Start on Home, navigate to Family tab
      expect(find.byKey(const Key('nav_destination_family')), findsOneWidget);
      await tester.tap(find.byKey(const Key('nav_destination_family')));
      await tester.pumpAndSettle();

      expect(find.text('My Patients'), findsWidgets);

      // Now simulate tapping a missed_dose push notification
      const missedDosePush = RemoteMessage(
        data: {
          'type': 'missed_dose',
          'patient_id': 'p1',
          'alert_id': 'alert-123',
        },
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      final handled = handler.handleNotificationTap(
        message: missedDosePush,
        userRole: role,
        navigate: (route) {
          if (route == '/home') {
            NotificationService.openHomeScreen();
          } else {
            NotificationService.openFamilyTab();
          }
        },
      );

      expect(handled, isTrue);
      await tester.pumpAndSettle();

      // Verified: router transitioned to Home screen and displays connected patients
      expect(find.text('Connected Patients'), findsOneWidget);
      expect(find.text('Abdul Alim'), findsOneWidget);
    });

    testWidgets(
        'patient tapping missed_dose push is ignored and does NOT change screen',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakePatientSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeWidgetMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(FakeWidgetGuardianRepo()),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Patient navigates to Medicine screen
      await tester.tap(find.byKey(const Key('nav_destination_medicine')));
      await tester.pumpAndSettle();
      expect(find.text('My Medicines'), findsOneWidget);

      // Patient receives a missed_dose push tap
      const missedDosePush = RemoteMessage(
        data: {'type': 'missed_dose', 'patient_id': 'p1'},
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      bool navigated = false;
      final handled = handler.handleNotificationTap(
        message: missedDosePush,
        userRole: role,
        navigate: (route) {
          navigated = true;
          NotificationService.openHomeScreen();
        },
      );

      expect(handled, isFalse);
      expect(navigated, isFalse);

      await tester.pumpAndSettle();
      // Still on My Medicines screen
      expect(find.text('My Medicines'), findsOneWidget);
    });

    testWidgets(
        'guardian on Home screen tapping dose_taken_late push remains on Home with refreshed patient list',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeGuardianRepo = FakeWidgetGuardianRepo(
        patients: [
          const GuardianLinkItemModel(
            id: 'link-p1',
            name: 'Abdul Alim',
            status: 'active',
            createdAt: '2026-10-22T10:00:00+06:00',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeWidgetMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(fakeGuardianRepo),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      const doseTakenLatePush = RemoteMessage(
        data: {
          'type': 'dose_taken_late',
          'patient_id': 'p1',
          'dose_log_id': 'd1',
        },
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      bool navigated = false;
      final handled = handler.handleNotificationTap(
        message: doseTakenLatePush,
        userRole: role,
        navigate: (route) {
          navigated = true;
          if (route == '/home') {
            NotificationService.openHomeScreen();
          }
        },
      );

      expect(handled, isTrue);
      expect(navigated, isTrue);

      await tester.pumpAndSettle();
      expect(find.text('Connected Patients'), findsOneWidget);
    });

    testWidgets(
        'guardian tapping emergency or triage_yellow push opens patient dashboard',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeGuardianRepo = FakeWidgetGuardianRepo(
        patients: [
          const GuardianLinkItemModel(
            id: 'link-p1',
            patientId: 'p1',
            name: 'Abdul Alim',
            status: 'active',
            createdAt: '2026-10-22T10:00:00+06:00',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeWidgetMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(fakeGuardianRepo),
          guardianDashboardRepositoryProvider
              .overrideWithValue(FakeWidgetGuardianDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      const emergencyPush = RemoteMessage(
        data: {
          'type': 'emergency',
          'patient_id': 'p1',
          'alert_id': 'alert-em-1',
        },
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      final handled = handler.handleNotificationTap(
        message: emergencyPush,
        userRole: role,
        navigate: (route) {
          if (route.startsWith('/guardian/patients/')) {
            NotificationService.openPatientDashboard(route);
          } else if (route == '/home') {
            NotificationService.openHomeScreen();
          }
        },
      );

      expect(handled, isTrue);
      await tester.pumpAndSettle();
      expect(find.text("Abdul Alim's Health"), findsOneWidget);

      // Navigate back and verify triage_yellow push tap also opens patient dashboard
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Connected Patients'), findsOneWidget);

      const yellowPush = RemoteMessage(
        data: {
          'type': 'triage_yellow',
          'patient_id': 'p1',
          'alert_id': 'alert-yl-1',
        },
      );

      final handledYellow = handler.handleNotificationTap(
        message: yellowPush,
        userRole: role,
        navigate: (route) {
          if (route.startsWith('/guardian/patients/')) {
            NotificationService.openPatientDashboard(route);
          } else if (route == '/home') {
            NotificationService.openHomeScreen();
          }
        },
      );

      expect(handledYellow, isTrue);
      await tester.pumpAndSettle();
      expect(find.text("Abdul Alim's Health"), findsOneWidget);
    });
  });
}
