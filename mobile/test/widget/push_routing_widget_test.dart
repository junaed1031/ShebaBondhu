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
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';

class FakeWidgetReadingRepo extends ReadingRepository {
  FakeWidgetReadingRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    return const ReadingListResponseModel(readings: [], trend: null);
  }
}

class FakeWidgetMedicineRepo extends MedicineRepository {
  final List<MedicineModel> medicines;
  final TodayDosesResponseModel? todayDoses;
  final List<Map<String, String?>> recordedDoses = [];

  FakeWidgetMedicineRepo({
    this.medicines = const [],
    this.todayDoses,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async =>
      medicines;

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    return todayDoses ??
        const TodayDosesResponseModel(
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

  @override
  Future<RecordDoseResponseModel> recordDose(
    String doseLogId, {
    String? takenAt,
  }) async {
    recordedDoses.add({'dose_log_id': doseLogId, 'taken_at': takenAt});
    return RecordDoseResponseModel(
      id: doseLogId,
      status: 'taken',
      takenAt: takenAt ?? '2026-10-22T08:05:00+06:00',
      recordedAt: '2026-10-22T08:05:05+06:00',
      isLate: false,
      takenLate: false,
      canUndo: true,
    );
  }

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    return const WeeklyAdherenceResponseModel(days: [], averagePct: 100);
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
        'guardian tapping dose_taken_late or dose_confirmed push opens patient dashboard',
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

      const doseTakenLatePush = RemoteMessage(
        data: {
          'type': 'dose_taken_late',
          'patient_id': 'p1',
          'dose_log_id': 'd1',
        },
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      final handledLate = handler.handleNotificationTap(
        message: doseTakenLatePush,
        userRole: role,
        navigate: (route) {
          if (route.startsWith('/guardian/patients/')) {
            NotificationService.openPatientDashboard(route);
          } else if (route == '/home') {
            NotificationService.openHomeScreen();
          }
        },
      );

      expect(handledLate, isTrue);
      await tester.pumpAndSettle();
      expect(find.text("Abdul Alim's Health"), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();

      const doseConfirmedPush = RemoteMessage(
        data: {
          'type': 'dose_confirmed',
          'patient_id': 'p1',
          'dose_log_id': 'd1',
        },
      );

      final handledConfirmed = handler.handleNotificationTap(
        message: doseConfirmedPush,
        userRole: role,
        navigate: (route) {
          if (route.startsWith('/guardian/patients/')) {
            NotificationService.openPatientDashboard(route);
          } else if (route == '/home') {
            NotificationService.openHomeScreen();
          }
        },
      );

      expect(handledConfirmed, isTrue);
      await tester.pumpAndSettle();
      expect(find.text("Abdul Alim's Health"), findsOneWidget);
    });

    testWidgets(
        'patient tapping dose_prealert push opens Medicine tab and opens Taken sheet for that dose',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeMedRepo = FakeWidgetMedicineRepo(
        medicines: const [
          MedicineModel(
            id: 'med-1',
            name: 'Metformin',
            dose: '500mg',
            frequency: 'once',
            times: ['08:00'],
            startDate: '2026-10-01',
            isActive: true,
          ),
        ],
        todayDoses: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: '20261022_0800_med-1',
              medicineId: 'med-1',
              medicineName: 'Metformin',
              dose: '500mg',
              scheduledTime: '08:00',
              scheduledDate: '2026-10-22',
              scheduledAt: '2026-10-22T08:00:00+06:00',
              availableFrom: '2026-10-22T07:00:00+06:00',
              status: 'pending',
            ),
          ],
          summary: DoseSummaryModel(
            total: 1,
            taken: 0,
            missed: 0,
            pending: 1,
            due: 1,
            adherencePct: 0,
            adherenceStatus: 'red',
          ),
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakePatientSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(fakeMedRepo),
          guardianRepositoryProvider.overrideWithValue(FakeWidgetGuardianRepo()),
          readingRepositoryProvider.overrideWithValue(FakeWidgetReadingRepo()),
          doseClockProvider.overrideWithValue(
            () => DateTime(2026, 10, 22, 8, 22),
          ),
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

      const prealertPush = RemoteMessage(
        data: {
          'type': 'dose_prealert',
          'dose_log_id': '20261022_0800_med-1',
        },
      );

      final handler = container.read(pushNotificationHandlerProvider);
      final role = container.read(sessionProvider).userProfile?.role;

      final handled = handler.handleNotificationTap(
        message: prealertPush,
        userRole: role,
        navigate: (route) {
          if (route.startsWith('/medicines')) {
            final doseId =
                Uri.tryParse(route)?.queryParameters['openTakenDoseId'];
            NotificationService.openMedicineTab(doseLogId: doseId);
          }
        },
      );

      expect(handled, isTrue);
      await tester.pumpAndSettle();

      // Medicine tab is open AND Taken sheet for that dose opened automatically
      expect(find.text('My Medicines'), findsOneWidget);
      expect(find.text('When did you take it?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
      await tester.pumpAndSettle();

      expect(fakeMedRepo.recordedDoses.length, 1);
      expect(
        fakeMedRepo.recordedDoses.first['dose_log_id'],
        '20261022_0800_med-1',
      );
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
