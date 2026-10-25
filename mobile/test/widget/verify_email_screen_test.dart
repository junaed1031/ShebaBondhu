import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/verify_email_screen.dart';

class FakeUserInfoForVerify extends Fake implements UserInfo {
  @override
  final String providerId;

  FakeUserInfoForVerify({required this.providerId});
}

class FakeUserForVerify extends Fake implements User {
  @override
  final String uid;
  @override
  final String? email;
  @override
  final String? displayName;
  @override
  bool emailVerified;
  @override
  final List<UserInfo> providerData;

  bool reloadCalled = false;
  bool sendVerificationCalled = false;

  FakeUserForVerify({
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

class DynamicSessionNotifier extends SessionNotifier {
  final FakeUserForVerify user;
  final UserModel? profile;
  final SessionStatus initialStatus;

  DynamicSessionNotifier(
    this.user,
    this.profile, {
    this.initialStatus = SessionStatus.authenticated,
  });

  @override
  SessionState build() {
    if (initialStatus == SessionStatus.unregistered) {
      return SessionState.unregistered(user);
    }
    return SessionState.authenticated(user, profile!);
  }

  @override
  Future<bool> reloadUser() async {
    await user.reload();
    if (initialStatus == SessionStatus.unregistered) {
      state = SessionState.unregistered(user);
    } else {
      state = SessionState.authenticated(user, profile!);
    }
    return user.emailVerified;
  }
}

void main() {
  group('VerifyEmailScreen Widget Tests', () {
    testWidgets('renders all widgets properly in English',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'user-123',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Test Patient',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(
              () => DynamicSessionNotifier(user, profile),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: VerifyEmailScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Verify Your Email'), findsOneWidget);
      expect(
        find.textContaining('patient@example.com'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('verify_email_reload_button')), findsOneWidget);
      expect(find.text('I verified'), findsOneWidget);
      expect(find.byKey(const Key('verify_email_resend_button')), findsOneWidget);
      expect(find.text('Resend'), findsOneWidget);
      expect(find.byKey(const Key('verify_email_signout_button')), findsOneWidget);
    });

    testWidgets('renders all widgets properly in Bangla',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'user-123',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Test Patient',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(
              () => DynamicSessionNotifier(user, profile),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('bn'),
            home: VerifyEmailScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('আপনার ইমেইল ভেরিফাই করুন'), findsOneWidget);
      expect(find.text('আমি ভেরিফাই করেছি'), findsOneWidget);
      expect(find.text('পুনরায় পাঠান'), findsOneWidget);
      expect(find.text('লগ আউট'), findsOneWidget);
    });

    testWidgets('tapping I verified calls reloadUser and shows warning if still unverified',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'user-123',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Test Patient',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(
              () => DynamicSessionNotifier(user, profile),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: VerifyEmailScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('verify_email_reload_button')));
      await tester.pumpAndSettle();

      expect(user.reloadCalled, isTrue);
      expect(
        find.text(
            'Email is not verified yet. Please click the link sent to your email, or tap Resend.'),
        findsOneWidget,
      );
    });

    testWidgets('tapping Resend calls sendEmailVerification and starts cooldown',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'user-123',
        email: 'patient@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Test Patient',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(
              () => DynamicSessionNotifier(user, profile),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: VerifyEmailScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('verify_email_resend_button')));
      await tester.pump();

      expect(user.sendVerificationCalled, isTrue);
      expect(find.text('Resend (60s)'), findsOneWidget);
      expect(
        find.text(
            'Verification email sent to patient@example.com. Check your spam folder too.'),
        findsOneWidget,
      );

      // Advance 1 second
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend (59s)'), findsOneWidget);
    });
  });

  group('Router Redirection for Email Verification', () {
    testWidgets('redirects unverified email user from /home to /verify-email',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'unverified-1',
        email: 'unverified@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Unverified User',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(user, profile),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/verify-email'));
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
    });

    testWidgets('allows verified email user to stay on /home',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'verified-1',
        email: 'verified@example.com',
        emailVerified: true,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Verified User',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(user, profile),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/home'));
    });

    testWidgets('allows Google user to access /home without verification',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'google-user-1',
        email: 'google@gmail.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'google.com')],
      );
      final profile = UserModel(
        uid: user.uid,
        name: 'Google User',
        email: user.email,
        role: 'patient',
        consentGiven: true,
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(user, profile),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/home'));
    });

    testWidgets(
        'blocks unverified unregistered user from /register and redirects to /verify-email',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'unreg-unverified-1',
        email: 'newuser@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(
              user,
              null,
              initialStatus: SessionStatus.unregistered,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Must be on /verify-email and NOT on /register
      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/verify-email'));
      expect(find.byType(VerifyEmailScreen), findsOneWidget);
    });

    testWidgets(
        'allows verified unregistered user to access /register to create profile',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'unreg-verified-1',
        email: 'newuser@example.com',
        emailVerified: true,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(
              user,
              null,
              initialStatus: SessionStatus.unregistered,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/register'));
    });

    testWidgets(
        'unregistered user on /verify-email clicks I verified -> redirects to /register',
        (WidgetTester tester) async {
      final user = FakeUserForVerify(
        uid: 'unreg-flow-1',
        email: 'newuser@example.com',
        emailVerified: false,
        providerData: [FakeUserInfoForVerify(providerId: 'password')],
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => DynamicSessionNotifier(
              user,
              null,
              initialStatus: SessionStatus.unregistered,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/verify-email'));

      // User verifies their email externally
      user.emailVerified = true;

      // Tap I verified
      await tester.tap(find.byKey(const Key('verify_email_reload_button')));
      await tester.pumpAndSettle();

      // Now router should have redirected to /register
      expect(router.routerDelegate.currentConfiguration.uri.toString(),
          equals('/register'));
    });
  });
}
