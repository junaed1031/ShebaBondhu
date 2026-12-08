import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';

class FakeNavMedicineRepo extends MedicineRepository {
  FakeNavMedicineRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    return [
      const MedicineModel(
        id: 'med-nav-1',
        name: 'Metformin',
        dose: '500mg',
        frequency: 'twice',
        times: ['08:00', '20:00'],
        startDate: '2026-10-22',
        isActive: true,
      ),
    ];
  }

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

class FakeNavGuardianRepo extends GuardianRepository {
  final List<GuardianLinkItemModel> guardians;
  final List<GuardianLinkItemModel> patients;

  FakeNavGuardianRepo({
    this.guardians = const [],
    this.patients = const [],
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async => guardians;

  @override
  Future<List<GuardianLinkItemModel>> getMyPatients() async => patients;
}

class FakeNavChatRepo extends ChatRepository {
  FakeNavChatRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    return const ChatSessionListResponseModel(sessions: []);
  }
}

class FakeNavDoctorRepo extends DoctorRepository {
  FakeNavDoctorRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    return const DoctorSearchResponseModel(doctors: [], nextCursor: null);
  }
}

class FakeUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;

  FakeUser({this.uid = 'patient-123', this.email = 'patient@test.com'});

  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class FakeNavPatientSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeUser(uid: 'patient-123'),
      const UserModel(
        uid: 'patient-123',
        name: 'Rahim Uddin',
        role: 'patient',
        consentGiven: true,
      ),
    );
  }
}

class FakeNavGuardianSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeUser(uid: 'guardian-456', email: 'guardian@test.com'),
      const UserModel(
        uid: 'guardian-456',
        name: 'Sajid Ahmed',
        role: 'guardian',
        consentGiven: true,
      ),
    );
  }
}

void main() {
  group('Bottom Navigation Tests', () {
    testWidgets('patient keeps all 5 tabs and can navigate between them',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakeNavPatientSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeNavMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(FakeNavGuardianRepo()),
          chatRepositoryProvider.overrideWithValue(FakeNavChatRepo()),
          doctorRepositoryProvider.overrideWithValue(FakeNavDoctorRepo()),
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

      // Verify all 5 navigation tabs are rendered in bottom bar for patient
      expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_sheba_ai')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_medicine')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_doctor')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_family')), findsOneWidget);

      // Start on Home tab
      expect(find.textContaining('Rahim Uddin'), findsWidgets);

      // Tap on Medicine tab
      await tester.tap(find.byKey(const Key('nav_destination_medicine')));
      await tester.pumpAndSettle();

      // Verify Medicine list screen
      expect(find.text('My Medicines'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.byKey(const Key('add_medicine_fab')), findsOneWidget);

      // Tap on Sheba AI tab
      await tester.tap(find.byKey(const Key('nav_destination_sheba_ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat_disclaimer_banner')), findsOneWidget);
      expect(find.text('Ask Sheba AI'), findsOneWidget);

      // Tap on Doctor tab
      await tester.tap(find.byKey(const Key('nav_destination_doctor')));
      await tester.pumpAndSettle();
      expect(find.text('Find a Doctor'), findsOneWidget);
      expect(find.byKey(const Key('doctor_search_form_card')), findsOneWidget);

      // Tap on Family tab (Now implemented!)
      await tester.tap(find.byKey(const Key('nav_destination_family')));
      await tester.pumpAndSettle();

      // Verify Family tab shows patient family screen
      expect(find.text('Family & Guardians'), findsWidgets);
      expect(find.byKey(const Key('invite_guardian_button')), findsOneWidget);

      // Tap back to Home tab
      await tester.tap(find.byKey(const Key('nav_destination_home')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Rahim Uddin'), findsWidgets);
    });

    testWidgets(
        'guardian sees Home and Family tabs only, and Home lists connected patients with dashboard coming soon',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeGuardianRepo = FakeNavGuardianRepo(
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
          sessionProvider.overrideWith(() => FakeNavGuardianSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeNavMedicineRepo()),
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

      // Verify ONLY Home and Family tabs are visible
      expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_family')), findsOneWidget);

      // Other 3 tabs must NOT be present
      expect(find.byKey(const Key('nav_destination_sheba_ai')), findsNothing);
      expect(find.byKey(const Key('nav_destination_medicine')), findsNothing);
      expect(find.byKey(const Key('nav_destination_doctor')), findsNothing);

      // Verify Home tab displays connected patient and adherence status chip
      expect(find.text('Connected Patients'), findsOneWidget);
      expect(find.text('Abdul Alim'), findsOneWidget);
      expect(find.text('All taken / nothing due'), findsOneWidget);

      // Tap on Family tab
      await tester.tap(find.byKey(const Key('nav_destination_family')));
      await tester.pumpAndSettle();

      // Verify Guardian Family view
      expect(find.text('My Patients'), findsWidgets);
      expect(find.byKey(const Key('connect_with_patient_button')), findsOneWidget);
      expect(find.text('Abdul Alim'), findsOneWidget);
    });
  });
}
