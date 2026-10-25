import 'dart:async';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/routing/app_router.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';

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

  FakeUser({
    required this.uid,
    this.email = 'test@example.com',
    this.displayName = 'Test User',
    this.emailVerified = true,
    this.providerData = const [],
  });

  @override
  Future<String> getIdToken([bool forceRefresh = false]) async => 'mock-token-xyz';
}

class TestAuthRepository extends AuthRepository {
  final StreamController<User?> _controller = StreamController<User?>.broadcast();
  User? _mockUser;

  TestAuthRepository({required super.apiClient}) : super(firebaseAuth: null);

  void emitUser(User? user) {
    _mockUser = user;
    _controller.add(user);
  }

  @override
  Stream<User?> authStateChanges() => _controller.stream;

  @override
  User? get currentUser => _mockUser;

  @override
  Future<void> signOut() async {
    _mockUser = null;
    _controller.add(null);
  }

  @override
  Future<void> updateFcmToken({
    required String token,
    required String deviceId,
    String platform = 'android',
  }) async {
    // No-op for unit tests
  }

  void dispose() {
    _controller.close();
  }
}

void main() {
  group('sessionProvider and GoRouter stream-driven auth flow tests', () {
    late FakeUser fakeUser;

    setUp(() {
      fakeUser = FakeUser(uid: 'uid-test-123', email: 'test@example.com');
    });

    testWidgets(
        'signed-out -> sign-in event -> /me 404 -> router location is /register (without restart)',
        (WidgetTester tester) async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/me') {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: 404,
                    data: {
                      'error': {
                        'code': 'NOT_REGISTERED',
                        'message': 'No user profile found',
                      }
                    },
                  ),
                  type: DioExceptionType.badResponse,
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final apiClient = ApiClient(customDio: dio);
      final testRepo = TestAuthRepository(apiClient: apiClient);
      addTearDown(testRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(testRepo),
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

      // 1. Initial signed-out state: router location is /login
      testRepo.emitUser(null);
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/login'));
      expect(container.read(sessionProvider).status, equals(SessionStatus.unauthenticated));

      // 2. Sign-in event occurs while app is running -> /me 404 -> /register
      testRepo.emitUser(fakeUser);
      // Pump while stream event and async session check execute
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      final session = container.read(sessionProvider);
      expect(session.status, equals(SessionStatus.unregistered));
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/register'));
    });

    testWidgets(
        'sign-in event -> /me 200 without consent -> router location is /consent',
        (WidgetTester tester) async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/me') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'uid': 'uid-test-123',
                    'email': 'test@example.com',
                    'name': 'Rahela Begum',
                    'role': 'patient',
                    'language': 'bn',
                    'consent_given': false,
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final apiClient = ApiClient(customDio: dio);
      final testRepo = TestAuthRepository(apiClient: apiClient);
      addTearDown(testRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(testRepo),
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

      testRepo.emitUser(fakeUser);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      final session = container.read(sessionProvider);
      expect(session.status, equals(SessionStatus.consentMissing));
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/consent'));
    });

    testWidgets('sign-in event -> /me 200 with consent -> router location is /home',
        (WidgetTester tester) async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/me') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'uid': 'uid-test-123',
                    'email': 'test@example.com',
                    'name': 'Rahela Begum',
                    'role': 'patient',
                    'language': 'bn',
                    'consent_given': true,
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final apiClient = ApiClient(customDio: dio);
      final testRepo = TestAuthRepository(apiClient: apiClient);
      addTearDown(testRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(testRepo),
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

      testRepo.emitUser(fakeUser);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      final session = container.read(sessionProvider);
      expect(session.status, equals(SessionStatus.authenticated));
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/home'));
    });

    testWidgets('signed-in -> sign-out event -> router location is /login',
        (WidgetTester tester) async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/me') {
              return handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'uid': 'uid-test-123',
                    'name': 'Rahela Begum',
                    'role': 'patient',
                    'consent_given': true,
                  },
                ),
              );
            }
            return handler.next(options);
          },
        ),
      );

      final apiClient = ApiClient(customDio: dio);
      final testRepo = TestAuthRepository(apiClient: apiClient);
      addTearDown(testRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(testRepo),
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

      // Start signed in -> home
      testRepo.emitUser(fakeUser);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/home'));

      // Sign out
      await container.read(sessionProvider.notifier).signOut();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(container.read(sessionProvider).status, equals(SessionStatus.unauthenticated));
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/login'));
    });

    testWidgets('Dio timeout -> error state with retry',
        (WidgetTester tester) async {
      bool shouldTimeout = true;

      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path == '/me') {
              if (shouldTimeout) {
                return handler.reject(
                  DioException(
                    requestOptions: options,
                    type: DioExceptionType.connectionTimeout,
                    message: 'The connection timed out after 10 seconds.',
                  ),
                );
              } else {
                return handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 200,
                    data: {
                      'uid': 'uid-test-123',
                      'name': 'Rahela Begum',
                      'role': 'patient',
                      'consent_given': true,
                    },
                  ),
                );
              }
            }
            return handler.next(options);
          },
        ),
      );

      final apiClient = ApiClient(customDio: dio);
      final testRepo = TestAuthRepository(apiClient: apiClient);
      addTearDown(testRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(apiClient),
          authRepositoryProvider.overrideWithValue(testRepo),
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

      final notifier = container.read(sessionProvider.notifier);

      // Sign-in event triggers checkSession with Dio timeout
      testRepo.emitUser(fakeUser);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      final sessionError = container.read(sessionProvider);
      expect(sessionError.status, equals(SessionStatus.serverError));
      expect(sessionError.errorMessage, isNotNull);

      // Server recovers, user taps Retry
      shouldTimeout = false;
      unawaited(notifier.retry());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      final sessionRecovered = container.read(sessionProvider);
      expect(sessionRecovered.status, equals(SessionStatus.authenticated));
      expect(sessionRecovered.userProfile?.name, equals('Rahela Begum'));
      expect(router.routerDelegate.currentConfiguration.uri.toString(), equals('/home'));
    });
  });
}
