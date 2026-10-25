import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step1_screen.dart';

class FakeAuthRepository extends AuthRepository {
  bool registerCalled = false;
  RegisterRequest? capturedRequest;

  FakeAuthRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<UserModel> registerUser(RegisterRequest request) async {
    registerCalled = true;
    capturedRequest = request;
    return UserModel(
      uid: 'fake-uid-123',
      name: request.name,
      role: request.role,
      language: request.language,
      consentGiven: false,
    );
  }

  @override
  Stream<User?> authStateChanges() => Stream.value(null);
}

class FakeSessionNotifier extends SessionNotifier {
  final FakeAuthRepository fakeRepo;

  FakeSessionNotifier(this.fakeRepo);

  @override
  SessionState build() {
    return const SessionState(status: SessionStatus.unregistered);
  }

  @override
  Future<void> register(RegisterRequest request) async {
    await fakeRepo.registerUser(request);
  }
}

void main() {
  late FakeAuthRepository fakeAuthRepository;

  setUp(() {
    fakeAuthRepository = FakeAuthRepository();
  });

  Widget buildTestableWidget({
    Locale locale = const Locale('en'),
    FakeAuthRepository? repo,
  }) {
    final activeRepo = repo ?? fakeAuthRepository;
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(activeRepo),
        sessionProvider.overrideWith(() => FakeSessionNotifier(activeRepo)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const RegisterStep1Screen(),
      ),
    );
  }

  group('RegisterStep1Screen Widget & Validation Tests', () {
    void setPhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('renders all step 1 fields in English',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('Create your account'), findsOneWidget);
      expect(find.text('Step 1 of 2: Basic Information'), findsOneWidget);
      expect(find.byKey(const Key('register_name_field')), findsOneWidget);
      expect(find.byKey(const Key('register_dob_field')), findsOneWidget);
      expect(find.text('Gender'), findsOneWidget);
      expect(find.text('Select your role'), findsOneWidget);
      expect(find.byKey(const Key('register_role_patient')), findsOneWidget);
      expect(find.byKey(const Key('register_role_guardian')), findsOneWidget);
      expect(find.byKey(const Key('register_role_doctor')), findsOneWidget);
      expect(find.byKey(const Key('register_submit_button')), findsOneWidget);
    });

    testWidgets('shows validation errors when name is empty',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final submitFinder = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(find.text('Name is required'), findsOneWidget);
    });

    testWidgets('shows validation error when date of birth is empty',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Enter name but leave DOB empty
      await tester.enterText(
          find.byKey(const Key('register_name_field')), 'Rahela Begum');

      final submitFinder = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(find.text('Name is required'), findsNothing);
      expect(find.text('Date of birth is required'), findsOneWidget);
    });

    testWidgets('allows role selection between Patient, Guardian, and Doctor',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final guardianFinder = find.byKey(const Key('register_role_guardian'));
      await tester.ensureVisible(guardianFinder);
      await tester.tap(guardianFinder);
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('register_name_field')), 'Sajid');
      await tester.enterText(
          find.byKey(const Key('register_dob_field')), '1990-05-15');

      final submitFinder = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(fakeAuthRepository.registerCalled, isTrue);
      expect(fakeAuthRepository.capturedRequest?.role, equals('guardian'));
      expect(fakeAuthRepository.capturedRequest?.name, equals('Sajid'));
      expect(fakeAuthRepository.capturedRequest?.dateOfBirth, equals('1990-05-15'));
    });

    testWidgets('submits Doctor role correctly',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final doctorFinder = find.byKey(const Key('register_role_doctor'));
      await tester.ensureVisible(doctorFinder);
      await tester.tap(doctorFinder);
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('register_name_field')), 'Dr. Nasrin Akter');
      await tester.enterText(
          find.byKey(const Key('register_dob_field')), '1982-11-20');

      final submitFinder = find.byKey(const Key('register_submit_button'));
      await tester.ensureVisible(submitFinder);
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(fakeAuthRepository.registerCalled, isTrue);
      expect(fakeAuthRepository.capturedRequest?.role, equals('doctor'));
      expect(fakeAuthRepository.capturedRequest?.name, equals('Dr. Nasrin Akter'));
    });
  });
}
