import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/core/routing/main_navigation_scaffold.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/data/guardian_repository.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

class _FakeShellUser extends Fake implements User {
  @override
  final String uid;

  @override
  String? get email => 'user@test.com';

  _FakeShellUser({
    this.uid = 'shell-user-1',
  });

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class _StaticSessionNotifier extends SessionNotifier {
  final SessionState fixedState;

  _StaticSessionNotifier(this.fixedState);

  @override
  SessionState build() => fixedState;
}

class _FakeMedicineRepo extends MedicineRepository {
  _FakeMedicineRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async =>
      const [];

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    return const TodayDosesResponseModel(
      date: '2026-10-22',
      doses: [],
      summary: DoseSummaryModel(
        total: 0,
        taken: 0,
        missed: 0,
        pending: 0,
        due: 0,
        adherencePct: 100,
        adherenceStatus: 'green',
      ),
    );
  }
}

class _FakeGuardianRepo extends GuardianRepository {
  _FakeGuardianRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<GuardianLinkItemModel>> getMyGuardians() async => const [];

  @override
  Future<List<GuardianLinkItemModel>> getMyPatients() async => const [];
}

class _FakeChatRepo extends ChatRepository {
  _FakeChatRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    return const ChatSessionListResponseModel(sessions: []);
  }
}

void main() {
  group('AppTopBar', () {
    Widget buildTopBarApp({
      required SessionState sessionState,
      String title = 'সেবাবন্ধু',
      String? subtitle,
      List<Widget>? actions,
      Locale locale = const Locale('bn'),
      ThemeData? theme,
    }) {
      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              appBar: AppTopBar(
                title: title,
                subtitle: subtitle,
                actions: actions,
              ),
              body: const SizedBox.shrink(),
            ),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const Scaffold(
              key: Key('pushed_profile_route'),
              body: Center(child: Text('Profile Route')),
            ),
          ),
        ],
      );

      return ProviderScope(
        overrides: [
          sessionProvider.overrideWith(
            () => _StaticSessionNotifier(sessionState),
          ),
        ],
        child: MaterialApp.router(
          theme: theme ?? AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          routerConfig: router,
        ),
      );
    }

    testWidgets(
      'renders title, optional subtitle, actions, and Bangla initial',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildTopBarApp(
            title: 'সেবাবন্ধু',
            subtitle: 'ডিজিটাল স্বাস্থ্য সহকারী',
            actions: [
              IconButton(
                key: const Key('custom_top_bar_action'),
                onPressed: () {},
                icon: const Icon(Icons.history_rounded),
              ),
            ],
            sessionState: SessionState.authenticated(
              _FakeShellUser(),
              const UserModel(
                uid: 'u1',
                name: 'রাহেলা বেগম',
                role: 'patient',
                consentGiven: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('সেবাবন্ধু'), findsOneWidget);
        expect(find.text('ডিজিটাল স্বাস্থ্য সহকারী'), findsOneWidget);
        expect(find.byKey(const Key('custom_top_bar_action')), findsOneWidget);
        expect(find.text('রা'), findsOneWidget);
      },
    );

    testWidgets(
      'renders English two-letter initials and navigates to /profile on tap',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildTopBarApp(
            title: 'ShebaBondhu',
            locale: const Locale('en'),
            sessionState: SessionState.authenticated(
              _FakeShellUser(),
              const UserModel(
                uid: 'u2',
                name: 'Rahim Uddin',
                role: 'patient',
                consentGiven: true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('RU'), findsOneWidget);

        await tester.tap(find.byKey(const Key('app_top_bar_profile_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('pushed_profile_route')), findsOneWidget);
      },
    );

    testWidgets(
      'falls back to person icon when unauthenticated',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildTopBarApp(
            sessionState: const SessionState.unauthenticated(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
      },
    );
  });

  group('MainNavigationScaffold & PageTransitionsTheme', () {
    Future<void> pumpShellOnly({
      required WidgetTester tester,
      required SessionState sessionState,
      required ThemeData theme,
      Locale locale = const Locale('bn'),
      double textScale = 1.3,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final shellRouter = GoRouter(
        initialLocation: '/home',
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainNavigationScaffold(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/home',
                    builder: (context, state) => const Scaffold(
                      appBar: AppTopBar(title: 'সেবাবন্ধু'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/chat',
                    builder: (context, state) => const Scaffold(
                      appBar: AppTopBar(title: 'সেবা এআই'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/medicines',
                    builder: (context, state) => const Scaffold(
                      appBar: AppTopBar(title: 'আমার ওষুধসমূহ'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/doctor',
                    builder: (context, state) => const Scaffold(
                      appBar: AppTopBar(title: 'ডাক্তার'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/family',
                    builder: (context, state) => const Scaffold(
                      appBar: AppTopBar(title: 'পরিবার ও অভিভাবক'),
                      body: SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(
              () => _StaticSessionNotifier(sessionState),
            ),
          ],
          child: MaterialApp.router(
            theme: theme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child!,
              );
            },
            routerConfig: shellRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pumpAppRouter({
      required WidgetTester tester,
      required SessionState sessionState,
      required ThemeData theme,
      Locale locale = const Locale('bn'),
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          sessionProvider.overrideWith(
            () => _StaticSessionNotifier(sessionState),
          ),
          medicineRepositoryProvider.overrideWithValue(_FakeMedicineRepo()),
          guardianRepositoryProvider.overrideWithValue(_FakeGuardianRepo()),
          chatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: theme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            builder: (context, child) {
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(textScale),
                ),
                child: child!,
              );
            },
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'patient 5-tab Bangla shell renders cleanly without overflow on narrow viewport in light and dark themes',
      (WidgetTester tester) async {
        final patientSession = SessionState.authenticated(
          _FakeShellUser(uid: 'p1'),
          const UserModel(
            uid: 'p1',
            name: 'রাহেলা বেগম',
            role: 'patient',
            consentGiven: true,
          ),
        );

        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          await pumpShellOnly(
            tester: tester,
            sessionState: patientSession,
            theme: theme,
          );

          expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
          expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
          expect(
            find.byKey(const Key('nav_destination_sheba_ai')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('nav_destination_medicine')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('nav_destination_doctor')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('nav_destination_family')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'guardian 2-tab Bangla shell renders cleanly in light and dark themes',
      (WidgetTester tester) async {
        final guardianSession = SessionState.authenticated(
          _FakeShellUser(uid: 'g1'),
          const UserModel(
            uid: 'g1',
            name: 'সাজিদ আহমেদ',
            role: 'guardian',
            consentGiven: true,
          ),
        );

        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          await pumpShellOnly(
            tester: tester,
            sessionState: guardianSession,
            theme: theme,
          );

          expect(find.byKey(const Key('main_bottom_nav_bar')), findsOneWidget);
          expect(find.byKey(const Key('nav_destination_home')), findsOneWidget);
          expect(
            find.byKey(const Key('nav_destination_family')),
            findsOneWidget,
          );
          expect(
            find.byKey(const Key('nav_destination_sheba_ai')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'AppTheme configures consistent pageTransitionsTheme and animates pushed routes',
      (WidgetTester tester) async {
        for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
          final builders = theme.pageTransitionsTheme.builders;
          expect(builders[TargetPlatform.android], isNotNull);
          expect(builders[TargetPlatform.iOS], isNotNull);
          expect(builders[TargetPlatform.windows], isNotNull);
          expect(
            builders[TargetPlatform.android].runtimeType,
            builders[TargetPlatform.iOS].runtimeType,
          );
        }

        final patientSession = SessionState.authenticated(
          _FakeShellUser(uid: 'p-nav'),
          const UserModel(
            uid: 'p-nav',
            name: 'রাহেলা বেগম',
            role: 'patient',
            consentGiven: true,
          ),
        );

        await pumpAppRouter(
          tester: tester,
          sessionState: patientSession,
          theme: AppTheme.lightTheme,
          textScale: 1.0,
        );

        await tester.tap(find.byKey(const Key('home_appbar_profile_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('profile_edit_button')), findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    key: const Key('push_transition_test_button'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const Scaffold(
                            key: Key('pushed_route_screen'),
                            body: SizedBox.shrink(),
                          ),
                        ),
                      );
                    },
                    child: const Text('Push'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('push_transition_test_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        expect(find.byType(FadeTransition), findsWidgets);
        expect(find.byType(SlideTransition), findsWidgets);

        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pushed_route_screen')), findsOneWidget);
      },
    );
  });
}
