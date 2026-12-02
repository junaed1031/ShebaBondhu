import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';

class _FakePatientUser extends Fake implements User {
  @override
  String get uid => 'patient-home-1';

  @override
  String? get email => 'rahela@example.com';

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class _StaticPatientSessionNotifier extends SessionNotifier {
  final SessionState fixedState;

  _StaticPatientSessionNotifier(this.fixedState);

  @override
  SessionState build() => fixedState;
}

class _FakeHomeMedicineRepo extends MedicineRepository {
  bool shouldThrow;
  int calls = 0;

  _FakeHomeMedicineRepo({this.shouldThrow = false})
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    calls++;
    if (shouldThrow) {
      throw Exception('Medicine load error');
    }
    return const TodayDosesResponseModel(
      date: '2026-12-02',
      doses: [
        DoseLogModel(
          id: 'dose-1',
          medicineId: 'med-1',
          medicineName: 'Metformin',
          dose: '500mg',
          scheduledTime: '08:00',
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
        adherenceStatus: 'yellow',
      ),
    );
  }
}

class _FakeHomeReadingRepo extends ReadingRepository {
  int calls = 0;

  _FakeHomeReadingRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    calls++;
    if (type == 'bp') {
      return const ReadingListResponseModel(
        readings: [
          ReadingModel(
            id: 'bp-1',
            type: 'bp',
            unit: 'mmHg',
            systolic: 120,
            diastolic: 80,
            measuredAt: '2026-12-02T08:00:00+06:00',
            createdAt: '2026-12-02T08:00:00+06:00',
            severity: 'green',
          ),
        ],
      );
    }
    return const ReadingListResponseModel(readings: []);
  }
}

class _FakeHomeGuardianRepo extends GuardianRepository {
  int calls = 0;

  _FakeHomeGuardianRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async {
    calls++;
    return const [
      GuardianLinkItemModel(
        id: 'g-1',
        name: 'সাজিদ আহমেদ',
        status: 'active',
        createdAt: '2026-12-01T10:00:00+06:00',
      ),
    ];
  }
}

void main() {
  testWidgets(
      'HomeScreen renders Bangla dashboard sections and isolates section errors',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final medicineRepo = _FakeHomeMedicineRepo(shouldThrow: true);
    final readingRepo = _FakeHomeReadingRepo();
    final guardianRepo = _FakeHomeGuardianRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(
            () => _StaticPatientSessionNotifier(
              SessionState.authenticated(
                _FakePatientUser(),
                const UserModel(
                  uid: 'patient-home-1',
                  name: 'রাহেলা বেগম',
                  role: 'patient',
                  consentGiven: true,
                  bloodGroup: 'B+',
                  emergencyContact: '+8801712345678',
                ),
              ),
            ),
          ),
          medicineRepositoryProvider.overrideWithValue(medicineRepo),
          readingRepositoryProvider.overrideWithValue(readingRepo),
          guardianRepositoryProvider.overrideWithValue(guardianRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('bn'),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // App bar title & greeting header with user name + localized date
    expect(find.text('সেবাবন্ধু'), findsOneWidget);
    expect(find.byKey(const Key('home_greeting_header')), findsOneWidget);
    expect(find.textContaining('রাহেলা বেগম'), findsOneWidget);
    expect(find.byKey(const Key('home_greeting_date')), findsOneWidget);

    // Medicine section shows its own ErrorStateView without breaking Health Snapshot or Family Status
    expect(find.byKey(const Key('todays_medicines_error')), findsOneWidget);
    expect(find.byKey(const Key('health_snapshot_content')), findsOneWidget);
    expect(find.text('১২০/৮০'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('home_family_status_card')),
      200,
    );
    expect(find.byKey(const Key('home_family_status_card')), findsOneWidget);
    expect(find.text('সাজিদ আহমেদ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HomeScreen pull-to-refresh reloads all patient dashboard sections',
      (WidgetTester tester) async {
    final medicineRepo = _FakeHomeMedicineRepo();
    final readingRepo = _FakeHomeReadingRepo();
    final guardianRepo = _FakeHomeGuardianRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(
            () => _StaticPatientSessionNotifier(
              SessionState.authenticated(
                _FakePatientUser(),
                const UserModel(
                  uid: 'patient-home-1',
                  name: 'Rahim Uddin',
                  role: 'patient',
                  consentGiven: true,
                  bloodGroup: 'O+',
                  emergencyContact: '+8801712345678',
                ),
              ),
            ),
          ),
          medicineRepositoryProvider.overrideWithValue(medicineRepo),
          readingRepositoryProvider.overrideWithValue(readingRepo),
          guardianRepositoryProvider.overrideWithValue(guardianRepo),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: const HomeScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final initialMedCalls = medicineRepo.calls;
    final initialReadingCalls = readingRepo.calls;
    final initialGuardianCalls = guardianRepo.calls;

    await tester.fling(
      find.byKey(const Key('home_greeting_header')),
      const Offset(0, 500),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(medicineRepo.calls, greaterThan(initialMedCalls));
    expect(readingRepo.calls, greaterThan(initialReadingCalls));
    expect(guardianRepo.calls, greaterThan(initialGuardianCalls));
  });
}
