import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/theme/theme_mode_provider.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_settings_provider.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';
import 'package:sheba_bondhu/features/profile/data/profile_repository.dart';
import 'package:sheba_bondhu/features/profile/screens/profile_screen.dart';

class FakeProfileRepo extends ProfileRepository {
  Map<String, dynamic>? updatedData;

  FakeProfileRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<UserModel> updateProfile(Map<String, dynamic> updateData) async {
    updatedData = Map.from(updateData);
    return UserModel(
      uid: 'uid-patient-1',
      name: updateData['name'] as String? ?? 'Rahela Begum',
      role: 'patient',
      bloodGroup: updateData['blood_group'] as String? ?? 'B+',
      emergencyContact:
          updateData['emergency_contact'] as String? ?? '+8801798765432',
    );
  }
}

class FakeUser extends Fake implements User {
  @override
  String get uid => 'uid-patient-1';
  @override
  String? get email => 'rahela@example.com';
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
  late FakeProfileRepo fakeRepo;

  setUp(() {
    fakeRepo = FakeProfileRepo();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildProfileScreenWidget({required UserModel profile}) {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(fakeRepo),
        sessionProvider
            .overrideWith(() => FakeProfileSessionNotifier(profile)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ProfileScreen(),
      ),
    );
  }

  Widget buildHomeScreenWidget({required UserModel profile}) {
    return ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(fakeRepo),
        sessionProvider
            .overrideWith(() => FakeProfileSessionNotifier(profile)),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: HomeScreen(),
      ),
    );
  }


  group('ProfileScreen Widget Tests', () {
    testWidgets('renders patient profile details in view mode',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const profile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        email: 'rahela@example.com',
        phone: '+8801712345678',
        role: 'patient',
        bloodGroup: 'B+',
        conditions: ['Diabetes', 'Hypertension'],
        heightCm: 155.0,
        weightKg: 65.0,
        emergencyContact: '+8801798765432',
      );

      await tester.pumpWidget(buildProfileScreenWidget(profile: profile));
      await tester.pumpAndSettle();

      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Rahela Begum'), findsNWidgets(2));
      expect(find.text('rahela@example.com'), findsOneWidget);
      expect(find.text('+8801712345678'), findsOneWidget);
      expect(find.text('Patient'), findsOneWidget);
      expect(find.text('Diabetes'), findsOneWidget);
      expect(find.text('Hypertension'), findsOneWidget);
      expect(find.text('B+'), findsOneWidget);
      expect(find.text('155.0 cm'), findsOneWidget);
      expect(find.text('65.0 kg'), findsOneWidget);
      expect(find.text('+8801798765432'), findsOneWidget);
      expect(find.byKey(const Key('profile_edit_button')), findsOneWidget);
    });

    testWidgets('doctor profile displays specialty, BMDC and verification badge',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const doctorProfile = UserModel(
        uid: 'uid-doctor-1',
        name: 'Dr. Nasrin Akter',
        email: 'nasrin@example.com',
        role: 'doctor',
        specialty: 'Cardiology',
        bmdcNumber: 'A-12345',
        verificationStatus: 'pending',
      );

      await tester.pumpWidget(buildProfileScreenWidget(profile: doctorProfile));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nasrin Akter'), findsNWidgets(2));
      expect(find.text('Doctor'), findsOneWidget);
      expect(find.text('Cardiology'), findsOneWidget);
      expect(find.text('A-12345'), findsOneWidget);
      expect(find.text('Verification Pending'), findsOneWidget);
      expect(find.byKey(const Key('profile_verification_badge')), findsOneWidget);
    });

    testWidgets('toggles into edit mode and saves updated profile',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const profile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        email: 'rahela@example.com',
        role: 'patient',
        bloodGroup: 'B+',
      );

      await tester.pumpWidget(buildProfileScreenWidget(profile: profile));
      await tester.pumpAndSettle();

      // Tap Edit button
      await tester.tap(find.byKey(const Key('profile_edit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('profile_edit_name_field')), findsOneWidget);
      expect(find.byKey(const Key('profile_save_button')), findsOneWidget);
      expect(find.byKey(const Key('profile_cancel_button')), findsOneWidget);

      // Edit name
      await tester.enterText(
          find.byKey(const Key('profile_edit_name_field')), 'Rahela Updated');
      await tester.pumpAndSettle();

      // Tap Save
      await tester.tap(find.byKey(const Key('profile_save_button')));
      await tester.pumpAndSettle();

      expect(fakeRepo.updatedData, isNotNull);
      expect(fakeRepo.updatedData!['name'], 'Rahela Updated');
    });

    testWidgets('logout button opens confirmation dialog and cancel dismisses it',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      const profile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        email: 'rahela@example.com',
        role: 'patient',
      );

      await tester.pumpWidget(buildProfileScreenWidget(profile: profile));
      await tester.pumpAndSettle();

      final logoutButton = find.byKey(const Key('profile_logout_button'));
      await tester.ensureVisible(logoutButton);
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      expect(find.text('Sign out?'), findsOneWidget);
      expect(find.byKey(const Key('profile_logout_confirm_button')),
          findsOneWidget);
      expect(find.byKey(const Key('profile_logout_cancel_button')),
          findsOneWidget);

      await tester.tap(find.byKey(const Key('profile_logout_cancel_button')));
      await tester.pumpAndSettle();

      expect(find.text('Sign out?'), findsNothing);
    });

    testWidgets('tapping profile_theme_dark updates themeModeProvider to dark',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      SharedPreferences.setMockInitialValues({});

      const profile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        email: 'rahela@example.com',
        role: 'patient',
      );

      final container = ProviderContainer(
        overrides: [
          profileRepositoryProvider.overrideWithValue(fakeRepo),
          sessionProvider
              .overrideWith(() => FakeProfileSessionNotifier(profile)),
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
            home: ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), ThemeMode.system);

      final darkSegment = find.byKey(const Key('profile_theme_dark'));
      await tester.ensureVisible(darkSegment);
      await tester.tap(darkSegment);
      await tester.pumpAndSettle();

      expect(container.read(themeModeProvider), ThemeMode.dark);
    });

    testWidgets(
        'voice auto-send switch defaults to ON and updates voiceAutoSendProvider + SharedPreferences',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      SharedPreferences.setMockInitialValues({});

      const profile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        email: 'rahela@example.com',
        role: 'patient',
      );

      final container = ProviderContainer(
        overrides: [
          profileRepositoryProvider.overrideWithValue(fakeRepo),
          sessionProvider
              .overrideWith(() => FakeProfileSessionNotifier(profile)),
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
            home: ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(voiceAutoSendProvider), isTrue);
      final switchFinder =
          find.byKey(const Key('profile_voice_auto_send_switch'));
      await tester.ensureVisible(switchFinder);
      expect(find.text('Send voice messages automatically'), findsOneWidget);

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(container.read(voiceAutoSendProvider), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kVoiceAutoSendPrefsKey), isFalse);
    });
  });

  group('HomeScreen Complete Profile Prompt Tests', () {
    testWidgets('shows prompt when patient profile is incomplete',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      // Incomplete profile (no blood group, emergency contact, or conditions)
      const incompleteProfile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        role: 'patient',
        consentGiven: true,
      );

      await tester
          .pumpWidget(buildHomeScreenWidget(profile: incompleteProfile));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const Key('home_complete_profile_card')), findsOneWidget);
      expect(find.text('Complete your profile'), findsOneWidget);
      expect(find.byKey(const Key('home_complete_profile_button')),
          findsOneWidget);
      expect(find.byKey(const Key('home_appbar_profile_button')),
          findsOneWidget);
    });

    testWidgets('hides prompt when patient profile is complete',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      // Complete profile
      const completeProfile = UserModel(
        uid: 'uid-patient-1',
        name: 'Rahela Begum',
        role: 'patient',
        consentGiven: true,
        bloodGroup: 'B+',
        emergencyContact: '+8801798765432',
      );

      await tester
          .pumpWidget(buildHomeScreenWidget(profile: completeProfile));
      await tester.pumpAndSettle();

      expect(
          find.byKey(const Key('home_complete_profile_card')), findsNothing);
      expect(find.byKey(const Key('home_appbar_profile_button')),
          findsOneWidget);
    });
  });
}
