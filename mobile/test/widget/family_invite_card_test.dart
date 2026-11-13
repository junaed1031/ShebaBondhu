import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/family/screens/family_screen.dart';
import 'package:sheba_bondhu/features/family/widgets/guardian_card.dart';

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

class FakePatientSessionNotifier extends SessionNotifier {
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

class MockGuardianRepository extends GuardianRepository {
  InviteCodeModel? mockInviteCode;
  List<GuardianLinkItemModel> mockGuardians = [];

  MockGuardianRepository({this.mockInviteCode, List<GuardianLinkItemModel>? guardians})
      : mockGuardians = guardians ?? [],
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<InviteCodeModel> generateInviteCode() async {
    return mockInviteCode ??
        const InviteCodeModel(
          code: 'A7X9K2BM',
          expiresAt: '2026-10-24T10:00:00+06:00',
        );
  }

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async {
    return mockGuardians;
  }
}

void main() {
  group('InviteCard Widget Tests', () {
    testWidgets('InviteCard directly displays code, expiry time, Copy and Share buttons',
        (WidgetTester tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (MethodCall methodCall) async {
        return null;
      });

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const inviteCode = InviteCodeModel(
        code: 'A7X9K2BM',
        expiresAt: '2026-10-24T10:00:00+06:00',
      );

      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('en'),
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16.0),
              child: InviteCard(inviteCode: inviteCode),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the code is shown prominently in the card
      expect(find.byKey(const Key('guardian_invite_card')), findsOneWidget);
      expect(find.byKey(const Key('invite_code_display')), findsOneWidget);
      expect(find.text('A7X9K2BM'), findsOneWidget);

      // Verify expiry time is shown
      expect(find.byKey(const Key('invite_code_expiry_display')), findsOneWidget);
      expect(find.textContaining('Expires:'), findsOneWidget);

      // Verify Copy and Share buttons exist
      expect(find.byKey(const Key('invite_card_copy_button')), findsOneWidget);
      expect(find.byKey(const Key('invite_card_share_button')), findsOneWidget);
      expect(find.text('Copy Code'), findsOneWidget);
      expect(find.text('Share Code'), findsOneWidget);

      // Tap Copy button and verify SnackBar feedback
      await tester.tap(find.byKey(const Key('invite_card_copy_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Invite code copied to clipboard'), findsOneWidget);
    });

    testWidgets('Invite a guardian button in FamilyScreen generates and displays invite card with code and expiry',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = MockGuardianRepository(
        mockInviteCode: const InviteCodeModel(
          code: 'RAHELA48',
          expiresAt: '2026-10-24T12:00:00+06:00',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(() => FakePatientSessionNotifier()),
          guardianRepositoryProvider.overrideWithValue(repo),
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
            home: FamilyScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify "Invite a guardian" button is visible
      final inviteBtn = find.byKey(const Key('invite_guardian_button'));
      expect(inviteBtn, findsOneWidget);
      expect(find.byKey(const Key('guardian_invite_card')), findsNothing);

      // Tap "Invite a guardian"
      await tester.tap(inviteBtn);
      await tester.pumpAndSettle();

      // Verify the large card appears with the generated code and expiry
      expect(find.byKey(const Key('guardian_invite_card')), findsOneWidget);
      expect(find.text('RAHELA48'), findsOneWidget);
      expect(find.byKey(const Key('invite_code_expiry_display')), findsOneWidget);
      expect(find.byKey(const Key('invite_card_copy_button')), findsOneWidget);
      expect(find.byKey(const Key('invite_card_share_button')), findsOneWidget);
    });
  });
}

