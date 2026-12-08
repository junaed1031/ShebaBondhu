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
import 'package:sheba_bondhu/features/doctor/widgets/doctor_status_banner.dart';
import 'package:sheba_bondhu/features/profile/data/profile_repository.dart';
import 'package:sheba_bondhu/features/profile/screens/profile_screen.dart';

class _FakeDoctorAuthUser extends Fake implements User {
  @override
  String get uid => 'doc-1';
  @override
  String? get email => 'doc@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class _FakeDoctorSessionNotifier extends SessionNotifier {
  final UserModel doctorProfile;

  _FakeDoctorSessionNotifier(this.doctorProfile);

  @override
  SessionState build() {
    return SessionState.authenticated(_FakeDoctorAuthUser(), doctorProfile);
  }
}

class _FakeDoctorProfileRepository extends ProfileRepository {
  Map<String, dynamic>? lastUpdate;

  _FakeDoctorProfileRepository()
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<UserModel> updateProfile(Map<String, dynamic> updateData) async {
    lastUpdate = Map<String, dynamic>.from(updateData);
    return UserModel(
      uid: 'doc-1',
      name: updateData['name'] as String? ?? 'Dr. Karim',
      role: 'doctor',
      language: updateData['language'] as String? ?? 'en',
      specialty: updateData['specialty'] as String? ?? 'medicine',
      specialtyOther: updateData['specialty_other'] as String?,
      bmdcNumber: updateData['bmdc_number'] as String? ?? 'A-12345',
      verificationStatus: 'pending',
      city: updateData['city'] as String?,
      area: updateData['area'] as String?,
      chamberAddress: updateData['chamber_address'] as String?,
      consultationFee: updateData['consultation_fee'] as String?,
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

  group('DoctorStatusBanner Widget Tests', () {
    testWidgets('renders pending, approved, and rejected states in en and bn',
        (WidgetTester tester) async {
      for (final status in ['pending', 'approved', 'rejected']) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: DoctorStatusBanner(verificationStatus: status),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(Key('doctor_status_banner_$status')), findsOneWidget);
        if (status == 'pending') {
          expect(
            find.text(
              'Your account is waiting for verification, patients cannot see you yet.',
            ),
            findsOneWidget,
          );
        } else if (status == 'approved') {
          expect(
            find.text(
              'Your account is verified. Patients can now find your profile.',
            ),
            findsOneWidget,
          );
        } else {
          expect(
            find.text(
              'Your verification request was not approved. Please review your details and update your profile.',
            ),
            findsOneWidget,
          );
        }
      }

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('bn'),
          home: Scaffold(
            body: DoctorStatusBanner(verificationStatus: 'pending'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'আপনার অ্যাকাউন্টটি যাচাইকরণের অপেক্ষায় আছে, রোগীরা এখনো আপনাকে দেখতে পাবেন না।',
        ),
        findsOneWidget,
      );
    });
  });

  group('Doctor Role Shell & Profile Tests', () {
    testWidgets(
      'doctor sees only Home and Profile tabs, and pending doctor sees status banner without appointment actions',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        const doctor = UserModel(
          uid: 'doc-1',
          name: 'Dr. Karim',
          role: 'doctor',
          language: 'en',
          consentGiven: true,
          specialty: 'medicine',
          bmdcNumber: 'A-12345',
          verificationStatus: 'pending',
        );

        final container = ProviderContainer(
          overrides: [
            sessionProvider
                .overrideWith(() => _FakeDoctorSessionNotifier(doctor)),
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

        expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
        expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
        expect(
          find.byKey(const Key('nav_destination_profile')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('nav_destination_sheba_ai')), findsNothing);
        expect(find.byKey(const Key('nav_destination_medicine')), findsNothing);
        expect(find.byKey(const Key('nav_destination_doctor')), findsNothing);
        expect(find.byKey(const Key('nav_destination_family')), findsNothing);

        expect(
          find.byKey(const Key('doctor_status_banner_pending')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('doctor_appointments_tabs')), findsNothing);
        expect(
          find.byKey(const Key('doctor_home_sent_prescriptions_button')),
          findsNothing,
        );

        // Tap Profile tab -> opens ProfileScreen with status banner
        await tester.tap(find.byKey(const Key('nav_destination_profile')));
        await tester.pumpAndSettle();
        expect(find.text('My Profile'), findsOneWidget);
        expect(
          find.byKey(const Key('doctor_status_banner_pending')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'doctor Profile edit uses specialty dropdown, toggles other text field, and submits specialty_other only when other is chosen',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeDoctorProfileRepository();
        const doctor = UserModel(
          uid: 'doc-1',
          name: 'Dr. Karim',
          role: 'doctor',
          language: 'en',
          consentGiven: true,
          specialty: 'medicine',
          bmdcNumber: 'A-12345',
          verificationStatus: 'approved',
          city: 'Dhaka',
          area: 'Banani',
          chamberAddress: 'Praava Health',
          consultationFee: '1000 BDT',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider
                  .overrideWith(() => _FakeDoctorSessionNotifier(doctor)),
              profileRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('doctor_status_banner_approved')),
          findsOneWidget,
        );

        // Enter edit mode
        await tester.tap(find.byKey(const Key('profile_edit_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('profile_edit_specialty_dropdown')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('profile_edit_specialty_other_field')),
          findsNothing,
        );

        // Select "Other" -> shows specialty_other field
        await tester.tap(
          find.byKey(const Key('profile_edit_specialty_dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Other').last);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('profile_edit_specialty_other_field')),
          findsOneWidget,
        );

        // Submitting empty specialty_other fails validation
        await tester.ensureVisible(
          find.byKey(const Key('profile_save_button')),
        );
        await tester.tap(find.byKey(const Key('profile_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('Please specify your specialty'), findsOneWidget);
        expect(repo.lastUpdate, isNull);

        // Enter specialty_other and save
        await tester.enterText(
          find.byKey(const Key('profile_edit_specialty_other_field')),
          'Geriatric Care',
        );
        await tester.ensureVisible(
          find.byKey(const Key('profile_save_button')),
        );
        await tester.tap(find.byKey(const Key('profile_save_button')));
        await tester.pumpAndSettle();

        expect(repo.lastUpdate, isNotNull);
        expect(repo.lastUpdate!['specialty'], 'other');
        expect(repo.lastUpdate!['specialty_other'], 'Geriatric Care');
      },
    );
  });
}
