import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_repository.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/screens/guardian_dashboard_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/push_notification_handler.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

class FakeGuardianAuthUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;

  FakeGuardianAuthUser({
    this.uid = 'guardian-1',
    this.email = 'guardian@test.com',
  });

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class FakeGuardianSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeGuardianAuthUser(),
      const UserModel(
        uid: 'guardian-1',
        name: 'Sajid Ahmed',
        role: 'guardian',
        consentGiven: true,
        whatsappNumber: '+8801711111111',
      ),
    );
  }
}

class FakeFamilyGuardianRepository extends GuardianRepository {
  List<GuardianLinkItemModel> patients;
  bool shouldThrow;
  int getMyPatientsCalls = 0;

  FakeFamilyGuardianRepository({
    this.patients = const [],
    this.shouldThrow = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyPatients() async {
    getMyPatientsCalls++;
    if (shouldThrow) {
      throw const ApiException(
        code: 'INTERNAL_ERROR',
        message: 'Raw secret error stack trace',
        statusCode: 500,
      );
    }
    return patients;
  }

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async => [];
}

class FakeGuardianDashboardRepository extends GuardianDashboardRepository {
  GuardianPatientStatusModel statusResponse;
  ReadingListResponseModel sugarResponse;
  ReadingListResponseModel bpResponse;
  Map<String?, GuardianAlertsResponseModel> alertPages;

  Object? statusError;
  Object? readingsError;
  Object? alertsError;
  Object? loadMoreAlertsError;

  int statusCalls = 0;
  final List<int> requestedReadingDays = [];
  final List<String?> requestedAlertCursors = [];

  FakeGuardianDashboardRepository({
    GuardianPatientStatusModel? statusResponse,
    ReadingListResponseModel? sugarResponse,
    ReadingListResponseModel? bpResponse,
    Map<String?, GuardianAlertsResponseModel>? alertPages,
    this.statusError,
    this.readingsError,
    this.alertsError,
    this.loadMoreAlertsError,
  })  : statusResponse = statusResponse ?? _defaultStatus(),
        sugarResponse = sugarResponse ?? _defaultSugar(),
        bpResponse = bpResponse ?? _defaultBp(),
        alertPages = alertPages ??
            {
              null: const GuardianAlertsResponseModel(
                alerts: [],
                nextCursor: null,
              ),
            },
        super(apiClient: ApiClient(customDio: Dio()));

  static GuardianPatientStatusModel _defaultStatus() {
    return const GuardianPatientStatusModel(
      patientName: 'Rahela Begum',
      today: GuardianTodayStatusModel(
        adherenceStatus: 'yellow',
        adherencePct: 50,
        totalDoses: 4,
        takenDoses: 2,
        missedDoses: 1,
        pendingDoses: 1,
        doses: [
          GuardianDoseItemModel(
            medicineName: 'Metformin',
            dose: '500mg',
            scheduledTime: '08:00',
            status: 'taken',
            takenAt: '2026-10-22T08:10:00+06:00',
            takenLate: false,
          ),
          GuardianDoseItemModel(
            medicineName: 'Amlodipine',
            dose: '5mg',
            scheduledTime: '12:00',
            status: 'taken',
            takenAt: '2026-10-22T13:15:00+06:00',
            takenLate: true,
          ),
          GuardianDoseItemModel(
            medicineName: 'Gliclazide',
            dose: '80mg',
            scheduledTime: '14:00',
            status: 'missed',
          ),
          GuardianDoseItemModel(
            medicineName: 'Atorvastatin',
            dose: '10mg',
            scheduledTime: '22:00',
            status: 'pending',
          ),
        ],
        latestSugar: GuardianLatestSugarModel(
          value: 185,
          unit: 'mg/dL',
          context: 'fasting',
          measuredAt: '2026-10-22T07:00:00+06:00',
        ),
        latestBp: GuardianLatestBpModel(
          systolic: 145,
          diastolic: 92,
          measuredAt: '2026-10-22T07:15:00+06:00',
        ),
      ),
      weeklyAdherence: [
        DayAdherenceModel(
          date: '2026-10-22',
          adherencePct: 50,
          status: 'yellow',
        ),
        DayAdherenceModel(
          date: '2026-10-21',
          adherencePct: 100,
          status: 'green',
        ),
      ],
      whatsappCallUrl: 'https://wa.me/8801712345678',
    );
  }

  static ReadingListResponseModel _defaultSugar() {
    return const ReadingListResponseModel(
      readings: [
        ReadingModel(
          id: 'r-s-1',
          type: 'sugar',
          value: 185,
          unit: 'mg/dL',
          context: 'fasting',
          measuredAt: '2026-10-22T07:00:00+06:00',
          createdAt: '2026-10-22T07:05:00+06:00',
        ),
      ],
      trend: ReadingTrendModel(
        type: 'sugar',
        unit: 'mg/dL',
        count: 1,
        average: 185,
        min: 185,
        max: 185,
        direction: 'stable',
      ),
    );
  }

  static ReadingListResponseModel _defaultBp() {
    return const ReadingListResponseModel(
      readings: [
        ReadingModel(
          id: 'r-b-1',
          type: 'bp',
          unit: 'mmHg',
          systolic: 145,
          diastolic: 92,
          measuredAt: '2026-10-22T07:15:00+06:00',
          createdAt: '2026-10-22T07:20:00+06:00',
        ),
      ],
      trend: ReadingTrendModel(
        type: 'bp',
        unit: 'mmHg',
        count: 1,
        average: 145,
        min: 145,
        max: 145,
        diastolic: DiastolicStatsModel(average: 92, min: 92, max: 92),
        direction: 'stable',
      ),
    );
  }

  @override
  Future<GuardianPatientStatusModel> getPatientStatus(String patientId) async {
    statusCalls++;
    if (statusError != null) throw statusError!;
    return statusResponse;
  }

  @override
  Future<ReadingListResponseModel> getPatientReadings({
    required String patientId,
    required String type,
    int days = 7,
  }) async {
    requestedReadingDays.add(days);
    if (readingsError != null) throw readingsError!;
    return type == 'sugar' ? sugarResponse : bpResponse;
  }

  @override
  Future<GuardianAlertsResponseModel> getPatientAlerts({
    required String patientId,
    int limit = 20,
    String? cursor,
  }) async {
    requestedAlertCursors.add(cursor);
    if (cursor == null && alertsError != null) throw alertsError!;
    if (cursor != null && loadMoreAlertsError != null) {
      throw loadMoreAlertsError!;
    }
    return alertPages[cursor] ??
        const GuardianAlertsResponseModel(alerts: [], nextCursor: null);
  }
}

class _FakeNotificationService extends NotificationService {
  @override
  Future<void> showAlertNotification({
    required String title,
    required String body,
    String? payload,
  }) async {}
}

class _FakeGuardianDoctorRepository extends DoctorRepository {
  _FakeGuardianDoctorRepository()
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    return const DoctorSearchResponseModel(
      doctors: [
        PublicDoctorModel(
          id: 'doc-g-1',
          name: 'Dr. Nasrin Akter',
          specialty: 'medicine',
          specialtyEn: 'Medicine',
          specialtyBn: 'মেডিসিন',
          city: 'Dhaka',
          area: 'Dhanmondi',
          chamberAddress: 'Lab Aid Hospital',
          consultationFee: '800 BDT',
        ),
      ],
    );
  }

  @override
  Future<PublicDoctorModel> getDoctorProfile(String doctorId) async {
    return const PublicDoctorModel(
      id: 'doc-g-1',
      name: 'Dr. Nasrin Akter',
      specialty: 'medicine',
      specialtyEn: 'Medicine',
      specialtyBn: 'মেডিসিন',
      city: 'Dhaka',
      area: 'Dhanmondi',
      chamberAddress: 'Lab Aid Hospital',
      consultationFee: '800 BDT',
    );
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('Guardian Home & Patient Dashboard Widget Tests', () {
    testWidgets(
      'Guardian Home maps green, yellow, and red today_status chips, supports pull-to-refresh, and empty state navigates to Family tab',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeFamilyRepo = FakeFamilyGuardianRepository(
          patients: const [
            GuardianLinkItemModel(
              id: 'link-1',
              patientId: 'p-green',
              name: 'Rahela Begum',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'green',
            ),
            GuardianLinkItemModel(
              id: 'link-2',
              patientId: 'p-yellow',
              name: 'Karim Mia',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'yellow',
            ),
            GuardianLinkItemModel(
              id: 'link-3',
              patientId: 'p-red',
              name: 'Salma Khatun',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'red',
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
            guardianRepositoryProvider.overrideWithValue(fakeFamilyRepo),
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

        expect(find.text('Rahela Begum'), findsOneWidget);
        expect(find.text('Karim Mia'), findsOneWidget);
        expect(find.text('Salma Khatun'), findsOneWidget);

        expect(find.text('All taken / nothing due'), findsOneWidget);
        expect(find.text('A dose is late'), findsOneWidget);
        expect(find.text('Missed'), findsOneWidget);

        // Pull-to-refresh calls getMyPatients again
        final initialCalls = fakeFamilyRepo.getMyPatientsCalls;
        await tester.fling(
          find.text('Connected Patients'),
          const Offset(0, 800),
          1000,
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(fakeFamilyRepo.getMyPatientsCalls, greaterThan(initialCalls));

        // Now switch to empty state and verify link to Family tab
        fakeFamilyRepo.patients = const [];
        await container.read(patientListProvider.notifier).refresh();
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('guardian_home_empty')), findsOneWidget);
        expect(
          find.byKey(const Key('guardian_home_connect_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('guardian_home_connect_button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('connect_with_patient_button')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Guardian Home error state shows friendly message (no raw error) and Retry works',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeFamilyRepo = FakeFamilyGuardianRepository(shouldThrow: true);
        final container = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
            guardianRepositoryProvider.overrideWithValue(fakeFamilyRepo),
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

        expect(find.byKey(const Key('guardian_home_error')), findsOneWidget);
        expect(
          find.text('Could not load connected patients'),
          findsOneWidget,
        );
        expect(find.textContaining('Raw secret error'), findsNothing);

        fakeFamilyRepo.shouldThrow = false;
        fakeFamilyRepo.patients = const [
          GuardianLinkItemModel(
            id: 'link-1',
            patientId: 'p-1',
            name: 'Rahela Begum',
            status: 'active',
            createdAt: '2026-10-20T10:00:00+06:00',
            todayStatus: 'green',
          ),
        ];

        await tester.tap(find.byKey(const Key('guardian_home_retry_button')));
        await tester.pumpAndSettle();
        expect(find.text('Rahela Begum'), findsOneWidget);
      },
    );

    testWidgets(
      'Patient dashboard renders read-only status, doses, neutral readings, 7/30 toggle, WhatsApp, and Doctor button',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeFamilyRepo = FakeFamilyGuardianRepository(
          patients: const [
            GuardianLinkItemModel(
              id: 'link-1',
              patientId: 'patient-1',
              name: 'Rahela Begum',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'yellow',
            ),
          ],
        );
        final fakeDashboardRepo = FakeGuardianDashboardRepository();
        Uri? launchedUri;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
              guardianRepositoryProvider.overrideWithValue(fakeFamilyRepo),
              guardianDashboardRepositoryProvider
                  .overrideWithValue(fakeDashboardRepo),
              doctorRepositoryProvider
                  .overrideWithValue(_FakeGuardianDoctorRepository()),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: GuardianDashboardScreen(
                patientId: 'patient-1',
                initialPatientName: 'Rahela Begum',
                urlLauncher: (uri) async {
                  launchedUri = uri;
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top card: status chip + counts
        expect(
          find.byKey(const Key('guardian_top_status_card')),
          findsOneWidget,
        );
        expect(find.text('A dose is late'), findsOneWidget);
        expect(find.text('50% adherence'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_taken_count_box')),
            matching: find.text('2'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_missed_count_box')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_pending_count_box')),
            matching: find.text('1'),
          ),
          findsOneWidget,
        );

        // Today's doses list with all 4 chip states and NO edit/taken actions
        expect(find.text('Metformin'), findsOneWidget);
        expect(find.text('Amlodipine'), findsOneWidget);
        expect(find.text('Gliclazide'), findsOneWidget);
        expect(find.text('Atorvastatin'), findsOneWidget);
        expect(find.text('Taken 8:10 AM'), findsOneWidget);
        expect(find.text('Taken late 1:15 PM'), findsOneWidget);
        expect(find.text('Add Medicine'), findsNothing);
        expect(find.text('Add reading'), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);

        // Neutral readings display (no normal/high/low labels)
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_latest_sugar_tile')),
            matching: find.text('185'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_latest_sugar_tile')),
            matching: find.text('mg/dL'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_latest_bp_tile')),
            matching: find.text('145/92'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('guardian_latest_bp_tile')),
            matching: find.text('mmHg'),
          ),
          findsOneWidget,
        );
        expect(find.text('Normal'), findsNothing);
        expect(find.textContaining('High'), findsNothing);
        expect(find.textContaining('Low'), findsNothing);

        // Weekly adherence bar chart reused
        expect(find.byKey(const Key('weekly_adherence_card')), findsOneWidget);
        expect(find.text('Average: 75%'), findsOneWidget);

        // WhatsApp button launches wa.me URL
        await tester.tap(
          find.byKey(const Key('guardian_whatsapp_call_button')),
        );
        await tester.pumpAndSettle();
        expect(launchedUri.toString(), 'https://wa.me/8801712345678');

        // 7 / 30 day toggle requests 30-day readings
        await tester.ensureVisible(
          find.byKey(const Key('guardian_readings_days_toggle')),
        );
        await tester.tap(find.text('30 days'));
        await tester.pumpAndSettle();
        expect(fakeDashboardRepo.requestedReadingDays, contains(30));

        // Doctor button opens read-only Doctor Search screen
        await tester.ensureVisible(
          find.byKey(const Key('guardian_doctor_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('guardian_doctor_button')));
        await tester.pumpAndSettle();
        expect(find.text('Find a Doctor'), findsOneWidget);
        expect(find.text('Dr. Nasrin Akter'), findsOneWidget);

        // Opening doctor profile from guardian view hides appointment button
        await tester.tap(find.byKey(const Key('doctor_card_doc-g-1')));
        await tester.pumpAndSettle();
        expect(find.text('Doctor Profile'), findsOneWidget);
        expect(
          find.byKey(const Key('doctor_request_appointment_button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'WhatsApp button is disabled with hint when url is null and shows friendly message when launch fails',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final nullUrlRepo = FakeGuardianDashboardRepository(
          statusResponse: const GuardianPatientStatusModel(
            patientName: 'Rahela Begum',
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
            whatsappCallUrl: null,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
              guardianDashboardRepositoryProvider
                  .overrideWithValue(nullUrlRepo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: GuardianDashboardScreen(patientId: 'patient-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = tester.widget<FilledButton>(
          find.byKey(const Key('guardian_whatsapp_call_button')),
        );
        expect(btn.onPressed, isNull);
        expect(
          find.byKey(const Key('guardian_whatsapp_disabled_hint')),
          findsOneWidget,
        );

        // Now verify launch failure shows friendly message
        final failingLaunchRepo = FakeGuardianDashboardRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
              guardianDashboardRepositoryProvider
                  .overrideWithValue(failingLaunchRepo),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: GuardianDashboardScreen(
                patientId: 'patient-2',
                urlLauncher: (_) async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('guardian_whatsapp_call_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Could not open WhatsApp on this device.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '403 from guardian endpoint shows "Access removed by the patient", navigates back, and refreshes patient list',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeFamilyRepo = FakeFamilyGuardianRepository(
          patients: const [
            GuardianLinkItemModel(
              id: 'link-1',
              patientId: 'patient-revoked',
              name: 'Rahela Begum',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'green',
            ),
          ],
        );

        final fakeDashboardRepo = FakeGuardianDashboardRepository(
          statusError: const ApiException(
            code: 'FORBIDDEN',
            message: 'Forbidden: active guardian link required',
            statusCode: 403,
          ),
        );

        final container = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
            guardianRepositoryProvider.overrideWithValue(fakeFamilyRepo),
            guardianDashboardRepositoryProvider
                .overrideWithValue(fakeDashboardRepo),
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

        final callsBeforeTap = fakeFamilyRepo.getMyPatientsCalls;

        // Simulate patient revoking access before guardian taps card
        fakeFamilyRepo.patients = const [];

        await tester.tap(find.byKey(const Key('guardian_patient_card_link-1')));
        await tester.pumpAndSettle();

        // Returned to Guardian Home, refreshed list, showed friendly message
        expect(find.text('Access removed by the patient'), findsOneWidget);
        expect(find.textContaining('active guardian link'), findsNothing);
        expect(find.byKey(const Key('guardian_home_empty')), findsOneWidget);
        expect(
          fakeFamilyRepo.getMyPatientsCalls,
          greaterThan(callsBeforeTap),
        );
      },
    );

    testWidgets(
      'Alert history renders missed-dose details and paginates with Load more button',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeDashboardRepo = FakeGuardianDashboardRepository(
          alertPages: {
            null: const GuardianAlertsResponseModel(
              alerts: [
                GuardianAlertItemModel(
                  id: 'alert-1',
                  type: 'missed_dose',
                  createdAt: '2026-10-22T09:00:00+06:00',
                  text: 'Rahela Begum missed a dose',
                  patientName: 'Rahela Begum',
                  missedDoses: [
                    GuardianMissedDoseItemModel(
                      medicineName: 'Metformin',
                      scheduledTime: '08:00',
                    ),
                  ],
                ),
              ],
              nextCursor: 'cursor-page-2',
            ),
            'cursor-page-2': const GuardianAlertsResponseModel(
              alerts: [
                GuardianAlertItemModel(
                  id: 'alert-2',
                  type: 'emergency',
                  createdAt: '2026-10-21T20:00:00+06:00',
                  text: 'Very high sugar detected',
                  patientName: 'Rahela Begum',
                ),
              ],
              nextCursor: null,
            ),
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
              guardianDashboardRepositoryProvider
                  .overrideWithValue(fakeDashboardRepo),
              doctorRepositoryProvider
                  .overrideWithValue(_FakeGuardianDoctorRepository()),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: GuardianDashboardScreen(patientId: 'patient-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('alerts_load_more_button')),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Rahela Begum missed a dose'), findsOneWidget);
        expect(find.textContaining('Metformin'), findsWidgets);
        expect(find.text('Very high sugar detected'), findsNothing);

        final loadMoreFinder = find.byKey(const Key('alerts_load_more_button'));
        expect(loadMoreFinder, findsOneWidget);

        await tester.ensureVisible(loadMoreFinder);
        await tester.tap(loadMoreFinder);
        await tester.pumpAndSettle();

        expect(
          fakeDashboardRepo.requestedAlertCursors,
          equals([null, 'cursor-page-2']),
        );
        expect(find.text('Rahela Begum missed a dose'), findsOneWidget);
        expect(find.text('Very high sugar detected'), findsOneWidget);
        expect(find.byKey(const Key('alerts_load_more_button')), findsNothing);
      },
    );

    testWidgets(
      'Foreground missed_dose push and app resume refresh visible guardian dashboard',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeDashboardRepo = FakeGuardianDashboardRepository();
        final container = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
            guardianDashboardRepositoryProvider
                .overrideWithValue(fakeDashboardRepo),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: GuardianDashboardScreen(patientId: 'patient-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final initialStatusCalls = fakeDashboardRepo.statusCalls;

        // 1. Simulate foreground missed_dose push triggering guardianPushRefreshProvider
        final handler = PushNotificationHandler(
          notificationService: _FakeNotificationService(),
        );
        await handler.handleForegroundMessage(
          message: const RemoteMessage(
            data: {'type': 'missed_dose', 'patient_id': 'patient-1'},
            notification: RemoteNotification(
              title: 'Missed Dose',
              body: 'Rahela missed a dose',
            ),
          ),
          userRole: 'guardian',
          onRefresh: () {
            container.read(guardianPushRefreshProvider.notifier).trigger();
          },
        );
        await tester.pumpAndSettle();
        expect(fakeDashboardRepo.statusCalls, greaterThan(initialStatusCalls));

        // 2. Simulate app resume
        final callsAfterPush = fakeDashboardRepo.statusCalls;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(fakeDashboardRepo.statusCalls, greaterThan(callsAfterPush));
      },
    );

    testWidgets(
      'Bangla locale renders Bangla strings across Guardian Home',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final fakeFamilyRepo = FakeFamilyGuardianRepository(
          patients: const [
            GuardianLinkItemModel(
              id: 'link-1',
              patientId: 'p-1',
              name: 'রাহেলা বেগম',
              status: 'active',
              createdAt: '2026-10-20T10:00:00+06:00',
              todayStatus: 'red',
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
            guardianRepositoryProvider.overrideWithValue(fakeFamilyRepo),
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
              locale: const Locale('bn'),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('সংযুক্ত রোগীগণ'), findsOneWidget);
        expect(find.text('রাহেলা বেগম'), findsOneWidget);
        expect(find.text('বাদ পড়েছে'), findsOneWidget);
      },
    );

    testWidgets(
      'Emergency alert in alert history shows time, latest reading (sugar & BP), and Open location in Maps when location exists',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        final parsedAlerts = GuardianAlertsResponseModel.fromJson(const {
          'alerts': [
            {
              'id': 'alert-em-loc',
              'type': 'emergency',
              'created_at': '2026-10-22T14:00:02+06:00',
              'text': 'Rahela Begum may need urgent help',
              'patient_name': 'Rahela Begum',
              'missed_doses': null,
              'location': {'lat': 23.8103, 'lng': 90.4125},
              'latest_reading': {
                'value': 420.0,
                'unit': 'mg/dL',
                'measured_at': '2026-10-22T13:55:00+06:00',
              },
            },
            {
              'id': 'alert-em-bp-noloc',
              'type': 'emergency',
              'created_at': '2026-10-21T10:15:00+06:00',
              'text': 'Rahela Begum may need urgent help',
              'patient_name': 'Rahela Begum',
              'missed_doses': null,
              'location': null,
              'latest_reading': {
                'value': '190/125',
                'unit': 'mmHg',
                'measured_at': '2026-10-21T10:10:00+06:00',
              },
            },
          ],
          'next_cursor': null,
        });

        final fakeDashboardRepo = FakeGuardianDashboardRepository(
          alertPages: {null: parsedAlerts},
        );
        Uri? launchedUri;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => FakeGuardianSessionNotifier()),
              guardianDashboardRepositoryProvider
                  .overrideWithValue(fakeDashboardRepo),
              doctorRepositoryProvider
                  .overrideWithValue(_FakeGuardianDoctorRepository()),
            ],
            child: MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('en'),
              home: GuardianDashboardScreen(
                patientId: 'patient-1',
                urlLauncher: (uri) async {
                  launchedUri = uri;
                  return true;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('guardian_alert_item_alert-em-bp-noloc')),
          400,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('guardian_alert_reading_alert-em-loc')),
          findsOneWidget,
        );
        expect(find.text('Latest reading: 420 mg/dL'), findsOneWidget);
        expect(
          find.byKey(const Key('guardian_alert_open_maps_alert-em-loc')),
          findsOneWidget,
        );

        expect(
          find.byKey(const Key('guardian_alert_reading_alert-em-bp-noloc')),
          findsOneWidget,
        );
        expect(find.text('Latest reading: 190/125 mmHg'), findsOneWidget);
        expect(
          find.byKey(const Key('guardian_alert_open_maps_alert-em-bp-noloc')),
          findsNothing,
        );

        await tester.ensureVisible(
          find.byKey(const Key('guardian_alert_open_maps_alert-em-loc')),
        );
        await tester.tap(
          find.byKey(const Key('guardian_alert_open_maps_alert-em-loc')),
        );
        await tester.pumpAndSettle();

        expect(
          launchedUri.toString(),
          contains('https://www.google.com/maps/search/'),
        );
        expect(
          launchedUri?.queryParameters['query'],
          equals('23.8103,90.4125'),
        );
      },
    );
  });
}
