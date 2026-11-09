import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:firebase_auth/firebase_auth.dart';

class FakeNavMedicineRepo extends MedicineRepository {
  FakeNavMedicineRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    return [
      MedicineModel(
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

class FakeUser extends Fake implements User {
  @override
  String get uid => 'patient-123';
  @override
  String? get email => 'patient@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class FakeNavSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeUser(),
      const UserModel(
        uid: 'patient-123',
        name: 'Rahim Uddin',
        role: 'patient',
        consentGiven: true,
      ),
    );
  }
}

void main() {
  group('Bottom Navigation Tests', () {
    testWidgets('renders all 5 tabs and allows navigating between them',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakeNavSessionNotifier()),
          medicineRepositoryProvider.overrideWithValue(FakeNavMedicineRepo()),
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
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the 5 navigation tabs are rendered in bottom bar
      expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_sheba_ai')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_medicine')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_doctor')), findsOneWidget);
      expect(find.byKey(const Key('nav_destination_family')), findsOneWidget);

      // We start on Home tab
      expect(find.textContaining('Rahim Uddin'), findsWidgets);

      // Tap on Medicine tab
      await tester.tap(find.byKey(const Key('nav_destination_medicine')));
      await tester.pumpAndSettle();

      // Verify Medicine list screen is displayed with medicines
      expect(find.text('My Medicines'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.byKey(const Key('add_medicine_fab')), findsOneWidget);

      // Tap on Sheba AI tab
      await tester.tap(find.byKey(const Key('nav_destination_sheba_ai')));
      await tester.pumpAndSettle();

      // Verify Sheba AI Coming Soon screen is displayed
      expect(find.text('Sheba AI'), findsWidgets);
      expect(find.text('Coming Soon'), findsOneWidget);

      // Tap on Doctor tab
      await tester.tap(find.byKey(const Key('nav_destination_doctor')));
      await tester.pumpAndSettle();

      // Verify Doctor Coming Soon screen is displayed
      expect(find.text('Doctor'), findsWidgets);
      expect(find.text('Coming Soon'), findsOneWidget);

      // Tap on Family tab
      await tester.tap(find.byKey(const Key('nav_destination_family')));
      await tester.pumpAndSettle();

      // Verify Family Coming Soon screen is displayed
      expect(find.text('Family'), findsWidgets);
      expect(find.text('Coming Soon'), findsOneWidget);

      // Tap back to Home tab
      await tester.tap(find.byKey(const Key('nav_destination_home')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Rahim Uddin'), findsWidgets);
    });
  });
}
