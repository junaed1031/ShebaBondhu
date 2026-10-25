import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/login_screen.dart';

void main() {
  Widget buildTestableWidget({Locale locale = const Locale('en')}) {
    return ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const LoginScreen(),
      ),
    );
  }

  group('LoginScreen Widget Tests', () {
    testWidgets('renders all initial login widgets properly in English',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Title & Subtitle
      expect(find.text('Sign in to ShebaBondhu'), findsOneWidget);
      expect(find.text('Care and medicine tracking for your family'),
          findsOneWidget);

      // Email & Password Fields
      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('login_password_field')), findsOneWidget);

      // Buttons
      expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(
          find.byKey(const Key('login_toggle_mode_button')), findsOneWidget);
      expect(find.text("Don't have an account? Sign up"), findsOneWidget);
      expect(find.byKey(const Key('login_google_button')), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
    });

    testWidgets('renders all initial login widgets properly in Bangla',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget(locale: const Locale('bn')));
      await tester.pumpAndSettle();

      expect(find.text('সেবাবন্ধুতে লগইন করুন'), findsOneWidget);
      expect(find.text('পরিবারের স্বাস্থ্য ও ওষুধের যত্ন এক সাথে'),
          findsOneWidget);
      expect(find.text('লগইন করুন'), findsOneWidget);
      expect(find.text('অ্যাকাউন্ট নেই? নতুন অ্যাকাউন্ট খুলুন'), findsOneWidget);
      expect(find.text('Google দিয়ে চালিয়ে যান'), findsOneWidget);
    });

    testWidgets('shows validation errors when submitting empty form',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Tap submit with empty fields
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      // Expect validation error texts
      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
    });

    testWidgets('shows validation error for invalid email format',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Enter invalid email
      await tester.enterText(
          find.byKey(const Key('login_email_field')), 'not-an-email');
      await tester.enterText(
          find.byKey(const Key('login_password_field')), 'password123');

      // Tap submit
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a valid email address'), findsOneWidget);
      expect(find.text('Password is required'), findsNothing);
    });

    testWidgets('shows validation error for short password',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('login_email_field')), 'user@example.com');
      await tester.enterText(
          find.byKey(const Key('login_password_field')), '12345');

      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Password must be at least 6 characters'), findsOneWidget);
      expect(find.text('Email is required'), findsNothing);
    });

    testWidgets('toggles between Sign In and Create Account modes',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text("Don't have an account? Sign up"), findsOneWidget);
      expect(find.byKey(const Key('login_confirm_password_field')), findsNothing);

      // Toggle to Sign Up
      await tester.tap(find.byKey(const Key('login_toggle_mode_button')));
      await tester.pumpAndSettle();

      // Should now show Create account and confirm password field
      expect(find.text('Create account'), findsNWidgets(2)); // Title and submit button
      expect(find.text('Already have an account? Sign in'), findsOneWidget);
      expect(find.byKey(const Key('login_confirm_password_field')), findsOneWidget);

      // Toggle back to Sign In
      await tester.tap(find.byKey(const Key('login_toggle_mode_button')));
      await tester.pumpAndSettle();

      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text("Don't have an account? Sign up"), findsOneWidget);
      expect(find.byKey(const Key('login_confirm_password_field')), findsNothing);
    });

    testWidgets('shows validation error when confirm password is empty or mismatched',
        (WidgetTester tester) async {
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Toggle to Sign Up mode
      await tester.tap(find.byKey(const Key('login_toggle_mode_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('login_email_field')), 'newuser@example.com');
      await tester.enterText(
          find.byKey(const Key('login_password_field')), 'password123');

      // Submit with empty confirm password
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Please confirm your password'), findsOneWidget);

      // Enter mismatched confirm password
      await tester.enterText(
          find.byKey(const Key('login_confirm_password_field')), 'different123');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match'), findsOneWidget);
    });

    testWidgets('calls sendEmailVerification and shows SnackBar on successful sign-up',
        (WidgetTester tester) async {
      final mockUser = FakeUserForLogin(email: 'newuser@example.com');
      final fakeRepo = FakeAuthRepoForLogin(mockUser);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toggle to Sign Up mode
      await tester.tap(find.byKey(const Key('login_toggle_mode_button')));
      await tester.pumpAndSettle();

      // Fill in valid email, password, and matching confirm password
      await tester.enterText(
          find.byKey(const Key('login_email_field')), 'newuser@example.com');
      await tester.enterText(
          find.byKey(const Key('login_password_field')), 'password123');
      await tester.enterText(
          find.byKey(const Key('login_confirm_password_field')), 'password123');

      // Submit sign-up
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(fakeRepo.createUserCalled, isTrue);
      expect(mockUser.sendVerificationCalled, isTrue);
      expect(
        find.text(
            'Verification email sent to newuser@example.com. Check your spam folder too.'),
        findsOneWidget,
      );
    });
  });
}

class FakeUserForLogin extends Fake implements User {
  @override
  final String? email;
  bool sendVerificationCalled = false;

  FakeUserForLogin({this.email = 'newuser@example.com'});

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async {
    sendVerificationCalled = true;
  }
}

class FakeUserCredentialForLogin extends Fake implements UserCredential {
  @override
  final User? user;

  FakeUserCredentialForLogin(this.user);
}

class FakeAuthRepoForLogin extends AuthRepository {
  final FakeUserForLogin mockUser;
  bool createUserCalled = false;

  FakeAuthRepoForLogin(this.mockUser)
      : super(apiClient: ApiClient(customDio: Dio()), firebaseAuth: null);

  @override
  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    createUserCalled = true;
    return FakeUserCredentialForLogin(mockUser);
  }

  @override
  Stream<User?> authStateChanges() => Stream.value(null);
}

