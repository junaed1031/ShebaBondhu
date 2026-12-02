import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/home/widgets/family_status_card.dart';

class _FakeGuardianListRepository extends GuardianRepository {
  List<GuardianLinkItemModel> guardiansToReturn;
  bool shouldThrow;

  _FakeGuardianListRepository({
    this.guardiansToReturn = const [],
    this.shouldThrow = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async {
    if (shouldThrow) {
      throw Exception('Failed to load guardians');
    }
    return guardiansToReturn;
  }
}

void main() {
  Widget buildTestable({
    required _FakeGuardianListRepository repo,
    Locale locale = const Locale('en'),
  }) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            body: SingleChildScrollView(
              child: FamilyStatusCard(),
            ),
          ),
        ),
        GoRoute(
          path: '/family',
          builder: (context, state) => const Scaffold(
            key: Key('family_route_screen'),
            body: Center(child: Text('Family Route')),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [guardianRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        routerConfig: router,
      ),
    );
  }

  group('FamilyStatusCard Widget Tests', () {
    testWidgets('shows empty state with Connect a guardian action and navigates to /family',
        (WidgetTester tester) async {
      final repo = _FakeGuardianListRepository(guardiansToReturn: const []);
      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_family_status_empty')), findsOneWidget);
      expect(find.text('No guardians connected'), findsOneWidget);
      expect(
        find.byKey(const Key('home_connect_guardian_button')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('home_connect_guardian_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('family_route_screen')), findsOneWidget);
    });

    testWidgets('shows active and pending guardians with initials and status chips',
        (WidgetTester tester) async {
      final repo = _FakeGuardianListRepository(
        guardiansToReturn: const [
          GuardianLinkItemModel(
            id: 'g-1',
            name: 'Sajid Ahmed',
            status: 'active',
            createdAt: '2026-12-01T10:00:00+06:00',
          ),
          GuardianLinkItemModel(
            id: 'g-2',
            name: 'Nadia Islam',
            status: 'pending',
            createdAt: '2026-12-01T11:00:00+06:00',
          ),
          GuardianLinkItemModel(
            id: 'g-3',
            name: 'Revoked Person',
            status: 'revoked',
            createdAt: '2026-12-01T09:00:00+06:00',
          ),
        ],
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_family_status_card')), findsOneWidget);
      expect(find.text('Sajid Ahmed'), findsOneWidget);
      expect(find.text('SA'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);

      expect(find.text('Nadia Islam'), findsOneWidget);
      expect(find.text('NI'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);

      expect(find.text('Revoked Person'), findsNothing);
    });

    testWidgets('shows error state and retries on button tap',
        (WidgetTester tester) async {
      final repo = _FakeGuardianListRepository(shouldThrow: true);
      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_family_status_error')), findsOneWidget);
      expect(
        find.byKey(const Key('home_family_status_retry_button')),
        findsOneWidget,
      );

      repo.shouldThrow = false;
      repo.guardiansToReturn = const [
        GuardianLinkItemModel(
          id: 'g-1',
          name: 'Sajid Ahmed',
          status: 'active',
          createdAt: '2026-12-01T10:00:00+06:00',
        ),
      ];

      await tester.tap(find.byKey(const Key('home_family_status_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_family_status_error')), findsNothing);
      expect(find.byKey(const Key('home_family_status_card')), findsOneWidget);
      expect(find.text('Sajid Ahmed'), findsOneWidget);
    });
  });
}
