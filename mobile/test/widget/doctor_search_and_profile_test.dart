import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_profile_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_search_screen.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_card.dart';

class _FakeAuthUser extends Fake implements User {
  @override
  String get uid => 'patient-1';
  @override
  String? get email => 'patient@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class _FakePatientSession extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakeAuthUser(),
      const UserModel(
        uid: 'patient-1',
        name: 'Rahela Begum',
        role: 'patient',
        consentGiven: true,
      ),
    );
  }
}

class _FakeSearchDoctorRepository extends DoctorRepository {
  final List<({String? specialty, String? city, String? area, String? name, String? cursor})>
      searchCalls = [];
  Map<String?, DoctorSearchResponseModel> pages;
  Map<String, PublicDoctorModel> profiles;
  Object? searchError;
  Object? loadMoreError;

  _FakeSearchDoctorRepository({
    Map<String?, DoctorSearchResponseModel>? pages,
    Map<String, PublicDoctorModel>? profiles,
    this.searchError,
  })  : pages = pages ??
            {
              null: const DoctorSearchResponseModel(
                doctors: [
                  PublicDoctorModel(
                    id: 'dr-1',
                    name: 'Dr. Nasrin Akter',
                    specialty: 'medicine',
                    specialtyEn: 'Medicine',
                    specialtyBn: 'মেডিসিন',
                    city: 'Dhaka',
                    area: 'Dhanmondi',
                    chamberAddress: 'Lab Aid Hospital, Dhanmondi',
                    consultationFee: '800 BDT',
                  ),
                ],
                nextCursor: 'dr-1',
              ),
              'dr-1': const DoctorSearchResponseModel(
                doctors: [
                  PublicDoctorModel(
                    id: 'dr-2',
                    name: 'Dr. Tariq Hasan',
                    specialty: 'cardiology',
                    specialtyEn: 'Cardiology',
                    specialtyBn: 'হৃদরোগ (কার্ডিওলজি)',
                    city: 'Chattogram',
                    area: 'GEC Circle',
                    chamberAddress: 'Chevron Clinical Lab',
                    consultationFee: '1000 BDT',
                  ),
                ],
                nextCursor: null,
              ),
            },
        profiles = profiles ??
            {
              'dr-1': const PublicDoctorModel(
                id: 'dr-1',
                name: 'Dr. Nasrin Akter',
                specialty: 'medicine',
                specialtyEn: 'Medicine',
                specialtyBn: 'মেডিসিন',
                city: 'Dhaka',
                area: 'Dhanmondi',
                chamberAddress: 'Lab Aid Hospital, Dhanmondi',
                consultationFee: '800 BDT',
              ),
            },
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    searchCalls.add((
      specialty: specialty,
      city: city,
      area: area,
      name: name,
      cursor: cursor,
    ));
    if (cursor == null && searchError != null) {
      throw searchError!;
    }
    if (cursor != null && loadMoreError != null) {
      throw loadMoreError!;
    }
    return pages[cursor] ?? const DoctorSearchResponseModel(doctors: []);
  }

  @override
  Future<PublicDoctorModel> getDoctorProfile(String doctorId) async {
    final doc = profiles[doctorId];
    if (doc == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Doctor not found',
        statusCode: 404,
      );
    }
    return doc;
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('DoctorCard Widget Tests', () {
    testWidgets('renders name, specialty, area/city, and formatted fee in en and bn',
        (WidgetTester tester) async {
      const doctor = PublicDoctorModel(
        id: 'dr-1',
        name: 'Dr. Nasrin Akter',
        specialty: 'diabetes_endocrinology',
        specialtyEn: 'Diabetes & Endocrinology',
        specialtyBn: 'ডায়াবেটিস ও এন্ডোক্রাইনোলজি',
        city: 'Dhaka',
        area: 'Dhanmondi',
        consultationFee: '800 BDT',
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Scaffold(
            body: DoctorCard(
              doctor: doctor,
              locale: 'en',
              specialties: kFallbackSpecialties,
              divisions: kFallbackBdDivisions,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
      expect(find.text('Diabetes & Endocrinology'), findsOneWidget);
      expect(find.text('Dhanmondi, Dhaka'), findsOneWidget);
      expect(find.text('800 BDT'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('bn'),
          home: Scaffold(
            body: DoctorCard(
              doctor: doctor,
              locale: 'bn',
              specialties: kFallbackSpecialties,
              divisions: kFallbackBdDivisions,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ডায়াবেটিস ও এন্ডোক্রাইনোলজি'), findsOneWidget);
      expect(find.text('Dhanmondi, ঢাকা'), findsOneWidget);
      expect(find.text('৮০০ টাকা'), findsOneWidget);
    });
  });

  group('DoctorSearchScreen Widget Tests', () {
    testWidgets(
      'supports search form state (name, specialty, city, area), pagination, and opening profile',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeSearchDoctorRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(() => _FakePatientSession()),
              doctorRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorSearchScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
        expect(find.text('1 doctors found'), findsOneWidget);
        expect(
          find.byKey(const Key('doctor_search_load_more_button')),
          findsOneWidget,
        );

        // Load more pagination: error then retry succeeds
        repo.loadMoreError = const ApiException(
          code: 'NETWORK_ERROR',
          message: 'Temporary error',
        );
        await tester.ensureVisible(
          find.byKey(const Key('doctor_search_load_more_button')),
        );
        await tester.tap(
          find.byKey(const Key('doctor_search_load_more_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('doctor_search_load_more_error')),
          findsOneWidget,
        );

        repo.loadMoreError = null;
        await tester.ensureVisible(
          find.byKey(const Key('doctor_search_load_more_retry_button')),
        );
        await tester.tap(
          find.byKey(const Key('doctor_search_load_more_retry_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Dr. Tariq Hasan'), findsOneWidget);
        expect(find.text('2 doctors found'), findsOneWidget);

        // Enter name and area, choose specialty and city, then search
        await tester.enterText(
          find.byKey(const Key('doctor_search_name_field')),
          'Nasrin',
        );
        await tester.enterText(
          find.byKey(const Key('doctor_search_area_field')),
          'Dhanmondi',
        );
        await tester.tap(
          find.byKey(const Key('doctor_search_specialty_dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cardiology').last);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const Key('doctor_search_city_dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dhaka').last);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('doctor_search_submit_button')));
        await tester.pumpAndSettle();

        final latestSearch = repo.searchCalls.last;
        expect(latestSearch.name, 'Nasrin');
        expect(latestSearch.area, 'Dhanmondi');
        expect(latestSearch.specialty, 'cardiology');
        expect(latestSearch.city, 'Dhaka');

        // Clear filters resets form
        await tester.tap(find.byKey(const Key('doctor_search_clear_button')));
        await tester.pumpAndSettle();
        expect(repo.searchCalls.last.name, isNull);
        expect(repo.searchCalls.last.specialty, isNull);
        expect(repo.searchCalls.last.city, isNull);
        expect(repo.searchCalls.last.area, isNull);

        // Tap card -> opens DoctorProfileScreen with all public fields, enabled appointment button, NO call button
        await tester.tap(find.byKey(const Key('doctor_card_dr-1')));
        await tester.pumpAndSettle();

        expect(find.text('Doctor Profile'), findsOneWidget);
        expect(find.text('Lab Aid Hospital, Dhanmondi'), findsOneWidget);
        expect(find.text('800 BDT'), findsOneWidget);
        final appointmentButton = tester.widget<FilledButton>(
          find.byKey(const Key('doctor_request_appointment_button')),
        );
        expect(appointmentButton.onPressed, isNotNull);
        expect(
          find.byKey(const Key('doctor_request_appointment_hint')),
          findsNothing,
        );
        expect(find.text('Coming soon'), findsNothing);
        expect(find.textContaining('Call chamber'), findsNothing);

        await tester.tap(
          find.byKey(const Key('doctor_request_appointment_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Request Appointment'), findsOneWidget);
      },
    );

    testWidgets('shows error state with Retry and empty state',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _FakeSearchDoctorRepository(
        searchError: const ApiException(
          code: 'NETWORK_ERROR',
          message: 'Network down',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakePatientSession()),
            doctorRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: DoctorSearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('doctor_search_error')), findsOneWidget);
      expect(
        find.byKey(const Key('doctor_search_retry_button')),
        findsOneWidget,
      );

      // Retry -> empty state
      repo.searchError = null;
      repo.pages = {
        null: const DoctorSearchResponseModel(doctors: [], nextCursor: null),
      };
      await tester.tap(find.byKey(const Key('doctor_search_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('doctor_search_empty')), findsOneWidget);
      expect(find.text('No doctors found'), findsOneWidget);
    });

    testWidgets('DoctorProfileScreen hides appointment button in readOnly mode',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _FakeSearchDoctorRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            doctorRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: DoctorProfileScreen(
              doctorId: 'dr-1',
              readOnly: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
      expect(find.text('Lab Aid Hospital, Dhanmondi'), findsOneWidget);
      expect(
        find.byKey(const Key('doctor_request_appointment_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('doctor_request_appointment_hint')),
        findsNothing,
      );
    });
  });
}
