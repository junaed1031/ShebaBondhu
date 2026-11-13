import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/family/screens/connect_screen.dart';

class MockConnectGuardianRepo extends GuardianRepository {
  GuardianLinkResponseModel? successResponse;
  Object? errorToThrow;
  String? lastCodeReceived;

  MockConnectGuardianRepo({this.successResponse, this.errorToThrow})
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<GuardianLinkResponseModel> connectWithCode(String inviteCode) async {
    lastCodeReceived = inviteCode;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return successResponse ??
        const GuardianLinkResponseModel(
          id: 'link-101',
          guardianId: 'g-1',
          patientId: 'p-1',
          guardianName: 'Sajid',
          patientName: 'Rahela',
          status: 'pending',
          requestedAt: '2026-10-22T10:00:00+06:00',
          createdAt: '2026-10-22T10:00:00+06:00',
        );
  }

  @override
  Future<List<GuardianLinkItemModel>> getMyPatients() async => [];
}

void main() {
  group('ConnectScreen Widget & Form Validation Tests', () {
    testWidgets('shows validation error when invite code is empty',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo();
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap submit with empty code
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Invite code is required'), findsOneWidget);
    });

    testWidgets('shows validation error when invite code length is less than 8',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo();
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Enter 5 chars
      await tester.enterText(find.byKey(const Key('connect_invite_code_input')), 'A1B2C');
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Invite code must be 8 characters'), findsOneWidget);
    });

    testWidgets('auto-uppercases entered invite code',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo();
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Enter lowercase text
      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'a7x9k2bm',
      );
      await tester.pumpAndSettle();

      // Verify the field text has been automatically transformed to uppercase
      final textFormField = tester.widget<TextFormField>(
        find.byKey(const Key('connect_invite_code_input')),
      );
      expect(textFormField.controller?.text, 'A7X9K2BM');
    });

    testWidgets('displays clear error message when code is invalid / not found',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo(
        errorToThrow: const ApiException(
          code: 'CODE_NOT_FOUND',
          statusCode: 404,
          message: 'Invite code not found or invalid',
        ),
      );
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'A7X9K2BM',
      );
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
      expect(
        find.text('Invalid invite code. Please check and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('displays clear error message when code is expired',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo(
        errorToThrow: const ApiException(
          code: 'CODE_NOT_FOUND',
          statusCode: 404,
          message: 'Invite code has expired',
        ),
      );
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'EXPIRED1',
      );
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
      expect(
        find.text('This invite code has expired. Please ask the patient for a new code.'),
        findsOneWidget,
      );
    });

    testWidgets('displays clear error message when code is already used',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo(
        errorToThrow: const ApiException(
          code: 'CODE_NOT_FOUND',
          statusCode: 404,
          message: 'Invite code has already been used',
        ),
      );
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'USEDONCE',
      );
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
      expect(
        find.text('This invite code has already been used.'),
        findsOneWidget,
      );
    });

    testWidgets('displays clear error message when rate limited',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo(
        errorToThrow: const ApiException(
          code: 'RATE_LIMITED',
          statusCode: 429,
          message: 'Rate limit exceeded: at most 5 failed connect attempts per hour allowed.',
        ),
      );
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'RATELIM1',
      );
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('connect_error_banner')), findsOneWidget);
      expect(
        find.text('Too many failed attempts. Please try again in an hour.'),
        findsOneWidget,
      );
    });

    testWidgets('successful connection calls API and triggers feedback',
        (WidgetTester tester) async {
      final repo = MockConnectGuardianRepo();
      final container = ProviderContainer(
        overrides: [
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
            home: ConnectScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('connect_invite_code_input')),
        'a7x9k2bm',
      );
      await tester.tap(find.byKey(const Key('connect_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.lastCodeReceived, 'A7X9K2BM');
      expect(find.text('Connection request sent successfully'), findsOneWidget);
    });
  });
}

