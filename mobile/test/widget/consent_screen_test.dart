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
import 'package:sheba_bondhu/features/auth/screens/consent_screen.dart';

class FakeConsentAuthRepository extends AuthRepository {
  bool recordConsentCalled = false;

  FakeConsentAuthRepository()
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<bool> recordConsent({bool consentGiven = true}) async {
    recordConsentCalled = true;
    return consentGiven;
  }

  @override
  Stream<User?> authStateChanges() => Stream.value(null);
}

class FakeConsentSessionNotifier extends SessionNotifier {
  final FakeConsentAuthRepository fakeRepo;

  FakeConsentSessionNotifier(this.fakeRepo);

  @override
  SessionState build() {
    return const SessionState(
      status: SessionStatus.consentMissing,
      userProfile: UserModel(
        uid: 'user-123',
        name: 'Rahela',
        role: 'patient',
        consentGiven: false,
      ),
    );
  }

  @override
  Future<void> giveConsent() async {
    await fakeRepo.recordConsent(consentGiven: true);
  }
}

void main() {
  late FakeConsentAuthRepository fakeRepo;

  setUp(() {
    fakeRepo = FakeConsentAuthRepository();
  });

  Widget buildTestableWidget({Locale locale = const Locale('en')}) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(fakeRepo),
        sessionProvider.overrideWith(() => FakeConsentSessionNotifier(fakeRepo)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ConsentScreen(),
      ),
    );
  }

  group('ConsentScreen Widget Tests', () {
    void setPhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('renders all consent points and disclaimers',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('Data Use & Privacy Consent'), findsNWidgets(2));
      expect(find.text('Data Use & Storage'), findsOneWidget);
      expect(find.text('AI is Guidance, Not Diagnosis'), findsOneWidget);
      expect(
          find.text('Family Sharing with Permission Only'), findsOneWidget);
      expect(find.byKey(const Key('consent_checkbox')), findsOneWidget);
      expect(find.byKey(const Key('consent_agree_button')), findsOneWidget);
    });

    testWidgets(
        'agree button is disabled until checkbox is checked, then calls giveConsent',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final buttonFinder = find.byKey(const Key('consent_agree_button'));
      final filledButton = tester.widget<FilledButton>(buttonFinder);

      // Agree button disabled initially
      expect(filledButton.onPressed, isNull);

      final checkboxFinder = find.byKey(const Key('consent_checkbox'));
      await tester.ensureVisible(checkboxFinder);
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();

      final enabledButton = tester.widget<FilledButton>(buttonFinder);
      expect(enabledButton.onPressed, isNotNull);

      // Tap Agree button
      await tester.ensureVisible(buttonFinder);
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();

      expect(fakeRepo.recordConsentCalled, isTrue);
    });
  });
}
