import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step2_screen.dart';
import 'package:sheba_bondhu/features/profile/data/profile_repository.dart';

class FakeProfileRepository extends ProfileRepository {
  Map<String, dynamic>? lastUpdateData;

  FakeProfileRepository()
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<UserModel> updateProfile(Map<String, dynamic> updateData) async {
    lastUpdateData = Map.from(updateData);
    return UserModel(
      uid: 'uid-test',
      name: 'Test User',
      role: 'patient',
      bloodGroup: updateData['blood_group'] as String?,
      emergencyContact: updateData['emergency_contact'] as String?,
    );
  }
}

class FakeUser extends Fake implements User {
  @override
  String get uid => 'uid-test';
  @override
  String? get email => 'test@example.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class FakeProfileSessionNotifier extends SessionNotifier {
  final UserModel initialProfile;
  FakeProfileSessionNotifier(this.initialProfile);

  @override
  SessionState build() {
    return SessionState.authenticated(FakeUser(), initialProfile);
  }
}

void main() {
  late FakeProfileRepository fakeProfileRepo;

  setUp(() {
    fakeProfileRepo = FakeProfileRepository();
  });

  Widget buildTestableWidget({
    required UserModel profile,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(fakeProfileRepo),
        sessionProvider
            .overrideWith(() => FakeProfileSessionNotifier(profile)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const RegisterStep2Screen(),
      ),
    );
  }


  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('RegisterStep2Screen Widget Tests', () {
    testWidgets('renders patient health profile with skip and save buttons',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const patientProfile = UserModel(
        uid: 'uid-patient',
        name: 'Rahela',
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(buildTestableWidget(profile: patientProfile));
      await tester.pumpAndSettle();

      expect(find.text('Complete Your Profile'), findsNWidgets(2));
      expect(find.text('Step 2 of 2: Health Profile (Optional)'), findsOneWidget);
      expect(find.byKey(const Key('step2_skip_button')), findsOneWidget);
      expect(find.byKey(const Key('step2_save_button')), findsOneWidget);
      expect(find.byKey(const Key('step2_blood_group_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('step2_height_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_weight_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_emergency_contact_field')), findsOneWidget);
    });

    testWidgets('renders guardian short form with WhatsApp field',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const guardianProfile = UserModel(
        uid: 'uid-guardian',
        name: 'Sajid',
        role: 'guardian',
        consentGiven: true,
      );

      await tester.pumpWidget(buildTestableWidget(profile: guardianProfile));
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 2: Guardian Details'), findsOneWidget);
      expect(find.byKey(const Key('step2_whatsapp_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_skip_button')), findsOneWidget);
      expect(find.byKey(const Key('step2_save_button')), findsOneWidget);
    });

    testWidgets('renders doctor form with BMDC number and specialty fields',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const doctorProfile = UserModel(
        uid: 'uid-doctor',
        name: 'Dr. Nasrin',
        role: 'doctor',
        consentGiven: true,
      );

      await tester.pumpWidget(buildTestableWidget(profile: doctorProfile));
      await tester.pumpAndSettle();

      expect(find.text('Step 2 of 2: Doctor Information'), findsOneWidget);
      expect(find.byKey(const Key('step2_bmdc_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_specialty_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_city_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_area_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_chamber_field')), findsOneWidget);
      expect(find.byKey(const Key('step2_fee_field')), findsOneWidget);
    });

    testWidgets('doctor form validates required BMDC number and specialty',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const doctorProfile = UserModel(
        uid: 'uid-doctor',
        name: 'Dr. Nasrin',
        role: 'doctor',
        consentGiven: true,
      );

      await tester.pumpWidget(buildTestableWidget(profile: doctorProfile));
      await tester.pumpAndSettle();

      // Tap save without filling required fields
      await tester.tap(find.byKey(const Key('step2_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('BMDC number is required'), findsOneWidget);
      expect(find.text('Specialty is required'), findsOneWidget);
      expect(fakeProfileRepo.lastUpdateData, isNull);
    });

    testWidgets('patient can select conditions and enter health profile',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const patientProfile = UserModel(
        uid: 'uid-patient',
        name: 'Rahela',
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(buildTestableWidget(profile: patientProfile));
      await tester.pumpAndSettle();

      // Tap Diabetes chip
      await tester.tap(find.byKey(const Key('condition_chip_Diabetes')));
      await tester.pumpAndSettle();

      // Select blood group
      await tester.tap(find.byKey(const Key('step2_blood_group_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('B+').last);
      await tester.pumpAndSettle();

      // Enter emergency contact
      await tester.enterText(
          find.byKey(const Key('step2_emergency_contact_field')), '+8801798765432');
      await tester.pumpAndSettle();

      // Save
      await tester.tap(find.byKey(const Key('step2_save_button')));
      await tester.pumpAndSettle();

      expect(fakeProfileRepo.lastUpdateData, isNotNull);
      expect(fakeProfileRepo.lastUpdateData!['conditions'], contains('Diabetes'));
      expect(fakeProfileRepo.lastUpdateData!['blood_group'], 'B+');
      expect(fakeProfileRepo.lastUpdateData!['emergency_contact'],
          '+8801798765432');
    });
  });
}
