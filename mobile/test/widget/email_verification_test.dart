import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';

class FakeUserInfo extends Fake implements UserInfo {
  @override
  final String providerId;

  FakeUserInfo({required this.providerId});
}

class FakeUser extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;
  @override
  final bool emailVerified;
  @override
  final List<UserInfo> providerData;

  bool reloadCalled = false;
  bool sendVerificationCalled = false;

  FakeUser({
    required this.uid,
    this.email = 'test@example.com',
    this.displayName = 'Test User',
    this.emailVerified = false,
    this.providerData = const [],
  });

  @override
  Future<void> reload() async {
    reloadCalled = true;
  }

  @override
  Future<void> sendEmailVerification([ActionCodeSettings? actionCodeSettings]) async {
    sendVerificationCalled = true;
  }

  @override
  Future<String> getIdToken([bool forceRefresh = false]) async => 'mock-token';
}

class StaticSessionNotifier extends SessionNotifier {
  final SessionState fixedState;

  StaticSessionNotifier(this.fixedState);

  @override
  SessionState build() => fixedState;
}

void main() {
  Widget buildTestableHomeScreen({
    required User user,
    Locale locale = const Locale('en'),
  }) {
    final profile = UserModel(
      uid: user.uid,
      name: user.displayName ?? 'Test User',
      email: user.email,
      role: 'patient',
      consentGiven: true,
    );

    return ProviderScope(
      overrides: [
        sessionProvider.overrideWith(
          () => StaticSessionNotifier(
            SessionState.authenticated(user, profile),
          ),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const HomeScreen(),
      ),
    );
  }

  group('Email Verification Banner Tests', () {
    testWidgets('shows banner for unverified email/password user in English',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-email-unverified',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      // Banner should be visible
      expect(find.byKey(const Key('home_email_verification_banner')),
          findsOneWidget);
      expect(find.text('Please verify your email'), findsOneWidget);
      expect(find.byKey(const Key('email_banner_resend_button')), findsOneWidget);
      expect(find.text('Resend'), findsOneWidget);
      expect(
          find.byKey(const Key('email_banner_verified_button')), findsOneWidget);
      expect(find.text('I verified'), findsOneWidget);
      expect(
          find.byKey(const Key('email_banner_dismiss_button')), findsOneWidget);
    });

    testWidgets('shows banner for unverified email/password user in Bangla',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-email-unverified-bn',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(
        user: user,
        locale: const Locale('bn'),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_email_verification_banner')),
          findsOneWidget);
      expect(find.text('অনুগ্রহ করে আপনার ইমেইল ভেরিফাই করুন'), findsOneWidget);
      expect(find.text('পুনরায় পাঠান'), findsOneWidget);
      expect(find.text('আমি ভেরিফাই করেছি'), findsOneWidget);
    });

    testWidgets('hides banner for Google users even if emailVerified is false',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-google',
        email: 'googleuser@gmail.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'google.com')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      // Banner should NOT be visible
      expect(find.byKey(const Key('home_email_verification_banner')),
          findsNothing);
      expect(find.text('Please verify your email'), findsNothing);
    });

    testWidgets('hides banner for verified email users',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-verified',
        email: 'verified@example.com',
        emailVerified: true,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      // Banner should NOT be visible
      expect(find.byKey(const Key('home_email_verification_banner')),
          findsNothing);
      expect(find.text('Please verify your email'), findsNothing);
    });

    testWidgets('dismiss button hides the banner', (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-dismiss-test',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_email_verification_banner')),
          findsOneWidget);

      // Tap dismiss
      await tester.tap(find.byKey(const Key('email_banner_dismiss_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_email_verification_banner')),
          findsNothing);
    });

    testWidgets(
        'I verified button calls user.reload() and hides the banner',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-reload-test',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_email_verification_banner')),
          findsOneWidget);
      expect(user.reloadCalled, isFalse);

      // Tap "I verified"
      await tester.tap(find.byKey(const Key('email_banner_verified_button')));
      await tester.pumpAndSettle();

      expect(user.reloadCalled, isTrue);
      expect(find.byKey(const Key('home_email_verification_banner')),
          findsNothing);
    });

    testWidgets(
        'Resend button calls sendEmailVerification and starts 60s cooldown',
        (WidgetTester tester) async {
      final user = FakeUser(
        uid: 'user-resend-test',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfo(providerId: 'password')],
      );

      await tester.pumpWidget(buildTestableHomeScreen(user: user));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('email_banner_resend_button')), findsOneWidget);
      expect(user.sendVerificationCalled, isFalse);

      // Tap Resend
      await tester.tap(find.byKey(const Key('email_banner_resend_button')));
      await tester.pump();

      expect(user.sendVerificationCalled, isTrue);

      // SnackBar message should be displayed
      expect(
        find.text(
            'Verification email sent to patient@example.com. Check your spam folder too.'),
        findsOneWidget,
      );

      // Button should now show cooldown countdown
      expect(find.text('Resend (60s)'), findsOneWidget);

      // Button is disabled during cooldown
      final buttonFinder = find.byKey(const Key('email_banner_resend_button'));
      final button = tester.widget<FilledButton>(buttonFinder);
      expect(button.onPressed, isNull);

      // Advance time by 1 second
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend (59s)'), findsOneWidget);

      // Advance time by 59 seconds to finish cooldown
      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Resend'), findsOneWidget);
    });
  });
}
