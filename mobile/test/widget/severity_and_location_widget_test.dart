import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';
import 'package:sheba_bondhu/features/readings/screens/add_reading_screen.dart';

class _FakePatientUser extends Fake implements User {
  @override
  String get uid => 'patient-1';

  @override
  String? get email => 'patient@test.com';

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class _FakePatientSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakePatientUser(),
      const UserModel(
        uid: 'patient-1',
        name: 'Rahela Begum',
        role: 'patient',
        language: 'en',
        consentGiven: true,
      ),
    );
  }
}

class _FakeWidgetGeolocatorClient implements GeolocatorClient {
  LocationPermission permission;
  LocationPermission requestResult;
  LocationCoordinates? lastKnown;
  int requestCalls = 0;
  int lastKnownCalls = 0;

  _FakeWidgetGeolocatorClient({
    this.permission = LocationPermission.unableToDetermine,
    this.requestResult = LocationPermission.whileInUse,
    this.lastKnown,
  });

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requestCalls++;
    permission = requestResult;
    return requestResult;
  }

  @override
  Future<LocationCoordinates?> getLastKnownPosition() async {
    lastKnownCalls++;
    return lastKnown;
  }
}

class _FakeChatDoctorRepository extends DoctorRepository {
  _FakeChatDoctorRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    return const DoctorSearchResponseModel(doctors: []);
  }
}

class _QueuedChatRepository extends ChatRepository {
  final List<SendMessageResponseModel> queuedResponses;
  final List<LocationCoordinates?> sentLocations = [];
  int _seq = 1;

  _QueuedChatRepository({List<SendMessageResponseModel>? queuedResponses})
      : queuedResponses = queuedResponses ?? [],
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    return const ChatSessionListResponseModel(sessions: []);
  }

  @override
  Future<ChatMessageListResponseModel> getSessionMessages(
    String sessionId, {
    int limit = 50,
    String? cursor,
  }) async {
    return ChatMessageListResponseModel(sessionId: sessionId, messages: []);
  }

  @override
  Future<SendMessageResponseModel> sendMessage({
    required String content,
    String? sessionId,
    String? language,
    LocationCoordinates? location,
  }) async {
    sentLocations.add(location);
    if (queuedResponses.isNotEmpty) {
      return queuedResponses.removeAt(0);
    }
    final seq = _seq++;
    return SendMessageResponseModel(
      sessionId: sessionId ?? 'session-1',
      userMessage: ChatMessageModel(
        id: 'u-$seq',
        role: 'user',
        content: content,
        createdAt: '2026-11-30T10:00:00+06:00',
      ),
      assistantMessage: ChatMessageModel(
        id: 'a-$seq',
        role: 'assistant',
        content: 'Default guidance reply',
        severity: 'green',
        createdAt: '2026-11-30T10:00:01+06:00',
      ),
      severity: 'green',
    );
  }
}

class _QueuedReadingRepository extends ReadingRepository {
  final String severity;
  final bool guardianNotified;
  final bool hasGuardians;
  final List<Map<String, dynamic>> submittedPayloads = [];

  _QueuedReadingRepository({
    this.severity = 'green',
    this.guardianNotified = false,
    this.hasGuardians = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingModel> addReading(Map<String, dynamic> payload) async {
    submittedPayloads.add(Map<String, dynamic>.from(payload));
    return ReadingModel(
      id: 'read-1',
      type: payload['type'] as String,
      value: (payload['value'] as num?)?.toDouble(),
      unit: (payload['unit'] as String?) ?? 'mmHg',
      systolic: payload['systolic'] as int?,
      diastolic: payload['diastolic'] as int?,
      context: payload['context'] as String?,
      measuredAt: payload['measured_at'] as String,
      createdAt: payload['measured_at'] as String,
      severity: severity,
      showEmergencyActions: severity == 'red',
      guardianNotified: guardianNotified,
      hasGuardians: hasGuardians,
    );
  }

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    return const ReadingListResponseModel(readings: [], trend: null);
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('ChatScreen Severity UI Widget Tests', () {
    testWidgets('green shows no extra severity card',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _QueuedChatRepository(
        queuedResponses: [
          const SendMessageResponseModel(
            sessionId: 's1',
            userMessage: ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Mild headache',
              createdAt: '2026-11-30T10:00:00+06:00',
            ),
            assistantMessage: ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Drink water and rest.',
              severity: 'green',
              createdAt: '2026-11-30T10:00:01+06:00',
            ),
            severity: 'green',
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakePatientSessionNotifier()),
            chatRepositoryProvider.overrideWithValue(repo),
            doctorRepositoryProvider
                .overrideWithValue(_FakeChatDoctorRepository()),
            geolocatorClientProvider
                .overrideWithValue(_FakeWidgetGeolocatorClient()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ChatScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Mild headache',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.text('Drink water and rest.'), findsOneWidget);
      expect(find.text('Please see a doctor soon'), findsNothing);
      expect(find.byKey(const Key('emergency_red_card')), findsNothing);
      expect(find.byKey(const Key('emergency_self_harm_card')), findsNothing);
    });

    testWidgets(
        'yellow shows "Please see a doctor soon" card and Find a doctor opens Doctor Search screen',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _QueuedChatRepository(
        queuedResponses: [
          const SendMessageResponseModel(
            sessionId: 's1',
            userMessage: ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Fever for 3 days',
              createdAt: '2026-11-30T10:00:00+06:00',
            ),
            assistantMessage: ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'You should get evaluated soon.',
              severity: 'yellow',
              createdAt: '2026-11-30T10:00:01+06:00',
            ),
            severity: 'yellow',
            suggestDoctor: true,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakePatientSessionNotifier()),
            chatRepositoryProvider.overrideWithValue(repo),
            doctorRepositoryProvider
                .overrideWithValue(_FakeChatDoctorRepository()),
            geolocatorClientProvider
                .overrideWithValue(_FakeWidgetGeolocatorClient()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ChatScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Fever for 3 days',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.text('Please see a doctor soon'), findsOneWidget);
      expect(find.byKey(const Key('find_doctor_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('find_doctor_button')));
      await tester.pumpAndSettle();

      expect(find.text('Find a Doctor'), findsOneWidget);
      expect(find.byKey(const Key('doctor_search_form_card')), findsOneWidget);
    });

    testWidgets(
        'red stays visible at top of chat, launches tel:999 & Maps hospital search, and navigates to Family on Connect a guardian',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _QueuedChatRepository(
        queuedResponses: [
          const SendMessageResponseModel(
            sessionId: 's1',
            userMessage: ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'I have chest pain',
              createdAt: '2026-11-30T10:00:00+06:00',
            ),
            assistantMessage: ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Emergency warning',
              severity: 'red',
              metadata: {'reason_code': 'chest_pain'},
              createdAt: '2026-11-30T10:00:01+06:00',
            ),
            severity: 'red',
            reasonCode: 'chest_pain',
            showEmergencyActions: true,
            guardianNotified: false,
            hasGuardians: false,
          ),
          // Follow-up green message should NOT dismiss the top emergency card
          const SendMessageResponseModel(
            sessionId: 's1',
            userMessage: ChatMessageModel(
              id: 'u2',
              role: 'user',
              content: 'Still waiting',
              createdAt: '2026-11-30T10:01:00+06:00',
            ),
            assistantMessage: ChatMessageModel(
              id: 'a2',
              role: 'assistant',
              content: 'Help is on the way.',
              severity: 'green',
              createdAt: '2026-11-30T10:01:01+06:00',
            ),
            severity: 'green',
          ),
        ],
      );

      final fakeGeo = _FakeWidgetGeolocatorClient(
        permission: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      final launchedUris = <Uri>[];
      String? navigatedTo;

      final router = GoRouter(
        initialLocation: '/chat',
        routes: [
          GoRoute(
            path: '/chat',
            builder: (context, state) => ChatScreen(
              urlLauncher: (uri) async {
                launchedUris.add(uri);
                return true;
              },
            ),
          ),
          GoRoute(
            path: '/family',
            builder: (context, state) {
              navigatedTo = '/family';
              return const Scaffold(body: Text('Family Tab Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakePatientSessionNotifier()),
            chatRepositoryProvider.overrideWithValue(repo),
            geolocatorClientProvider.overrideWithValue(fakeGeo),
          ],
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'I have chest pain',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('emergency_red_card')), findsOneWidget);
      expect(find.text('This may be serious'), findsOneWidget);
      expect(find.text('No guardian connected'), findsOneWidget);
      expect(
        find.byKey(const Key('emergency_connect_guardian_button')),
        findsOneWidget,
      );

      // Location was sent in POST /chat/messages
      expect(repo.sentLocations.last?.lat, equals(23.8103));
      expect(repo.sentLocations.last?.lng, equals(90.4125));

      // Call 999 launches tel:999
      await tester.tap(find.byKey(const Key('emergency_call_999_button')));
      await tester.pumpAndSettle();
      expect(launchedUris.last.toString(), equals('tel:999'));

      // Nearest hospitals launches Google Maps search with current coordinates
      await tester.tap(
        find.byKey(const Key('emergency_nearest_hospitals_button')),
      );
      await tester.pumpAndSettle();
      expect(
        launchedUris.last.toString(),
        contains('https://www.google.com/maps/search/'),
      );
      expect(
        launchedUris.last.queryParameters['query'],
        equals('hospital near 23.8103,90.4125'),
      );

      // Follow-up green message keeps the top emergency card visible
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Still waiting',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('emergency_red_card')), findsOneWidget);

      // Connect a guardian navigates to Family tab
      await tester.tap(
        find.byKey(const Key('emergency_connect_guardian_button')),
      );
      await tester.pumpAndSettle();
      expect(navigatedTo, equals('/family'));
      expect(find.text('Family Tab Screen'), findsOneWidget);
    });

    testWidgets(
        'self_harm RED shows supportive message and Call 999 only without hospitals or guardian status',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _QueuedChatRepository(
        queuedResponses: [
          const SendMessageResponseModel(
            sessionId: 's1',
            userMessage: ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'I want to hurt myself',
              createdAt: '2026-11-30T10:00:00+06:00',
            ),
            assistantMessage: ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Please reach out to someone you trust.',
              severity: 'red',
              metadata: {'reason_code': 'self_harm'},
              createdAt: '2026-11-30T10:00:01+06:00',
            ),
            severity: 'red',
            reasonCode: 'self_harm',
            showEmergencyActions: true,
            guardianNotified: false,
            hasGuardians: true,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakePatientSessionNotifier()),
            chatRepositoryProvider.overrideWithValue(repo),
            doctorRepositoryProvider
                .overrideWithValue(_FakeChatDoctorRepository()),
            geolocatorClientProvider
                .overrideWithValue(_FakeWidgetGeolocatorClient()),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ChatScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'I want to hurt myself',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('emergency_self_harm_card')), findsOneWidget);
      expect(find.byKey(const Key('emergency_call_999_button')), findsOneWidget);
      expect(find.byKey(const Key('emergency_red_card')), findsNothing);
      expect(find.text('This may be serious'), findsNothing);
      expect(
        find.byKey(const Key('emergency_nearest_hospitals_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('emergency_guardian_status')),
        findsNothing,
      );
    });
  });

  group('AddReadingScreen Severity & Location Flow Tests', () {
    testWidgets(
        'one-time location explanation dialog allows Not now and does not block reading save',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final readingRepo = _QueuedReadingRepository(
        severity: 'red',
        guardianNotified: true,
        hasGuardians: true,
      );
      final fakeGeo = _FakeWidgetGeolocatorClient(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            readingRepositoryProvider.overrideWithValue(readingRepo),
            geolocatorClientProvider.overrideWithValue(fakeGeo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: AddReadingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('sugar_value_field')), '450');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      // One-time explanation dialog appears before OS request
      expect(
        find.byKey(const Key('location_explanation_dialog')),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'to share your location with your guardian in an emergency',
        ),
        findsOneWidget,
      );

      // Tap Not now -> does not request OS permission, omits location, still saves reading & shows RED card
      await tester.tap(find.byKey(const Key('location_not_now_button')));
      await tester.pumpAndSettle();

      expect(fakeGeo.requestCalls, equals(0));
      expect(readingRepo.submittedPayloads.length, equals(1));
      expect(readingRepo.submittedPayloads.first.containsKey('location'), isFalse);
      expect(find.byKey(const Key('emergency_red_card')), findsOneWidget);
      expect(find.text('Your guardian has been notified'), findsOneWidget);
    });

    testWidgets(
        'granted location sends coordinates in POST /readings and shows alertFailed when has_guardians is true and guardian_notified is false',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final readingRepo = _QueuedReadingRepository(
        severity: 'red',
        guardianNotified: false,
        hasGuardians: true,
      );
      final fakeGeo = _FakeWidgetGeolocatorClient(
        permission: LocationPermission.denied,
        requestResult: LocationPermission.whileInUse,
        lastKnown: const LocationCoordinates(lat: 23.75, lng: 90.39),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            readingRepositoryProvider.overrideWithValue(readingRepo),
            geolocatorClientProvider.overrideWithValue(fakeGeo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: AddReadingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('sugar_value_field')), '450');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('location_allow_button')));
      await tester.pumpAndSettle();

      expect(fakeGeo.requestCalls, equals(1));
      expect(
        readingRepo.submittedPayloads.first['location'],
        equals({'lat': 23.75, 'lng': 90.39}),
      );
      expect(find.byKey(const Key('emergency_red_card')), findsOneWidget);
      expect(
        find.text('Alert could not be sent, please call someone'),
        findsOneWidget,
      );
    });

    testWidgets('yellow reading shows YellowDoctorCard in Bangla',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final readingRepo = _QueuedReadingRepository(severity: 'yellow');
      final fakeGeo = _FakeWidgetGeolocatorClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            readingRepositoryProvider.overrideWithValue(readingRepo),
            geolocatorClientProvider.overrideWithValue(fakeGeo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('bn'),
            home: AddReadingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('sugar_value_field')), '250');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('অনুগ্রহ করে শীঘ্রই একজন ডাক্তার দেখান'),
        findsOneWidget,
      );
      expect(find.text('ডাক্তার খুঁজুন'), findsOneWidget);
    });
  });
}
