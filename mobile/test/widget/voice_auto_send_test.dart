import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_input_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_settings_provider.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'patient-voice-auto-1';

  @override
  String? get email => 'patient@example.com';

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class _FakeSessionNotifier extends SessionNotifier {
  final String language;

  _FakeSessionNotifier({this.language = 'en'});

  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakeUser(),
      UserModel(
        uid: 'patient-voice-auto-1',
        name: 'Rahela Begum',
        role: 'patient',
        language: language,
        consentGiven: true,
      ),
    );
  }
}

class _FakeAutoSendChatRepository extends ChatRepository {
  final List<String> sentMessages = [];
  int confirmCalls = 0;
  PendingActionModel? nextPendingAction;
  int _seq = 1;

  _FakeAutoSendChatRepository({this.nextPendingAction})
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    return const ChatSessionListResponseModel(sessions: []);
  }

  @override
  Future<SendMessageResponseModel> sendMessage({
    required String content,
    String? sessionId,
    String? language,
    LocationCoordinates? location,
  }) async {
    sentMessages.add(content);
    final pending = nextPendingAction;
    nextPendingAction = null;
    return SendMessageResponseModel(
      sessionId: sessionId ?? 'session-auto-1',
      userMessage: ChatMessageModel(
        id: 'u-${_seq++}',
        role: 'user',
        content: content,
        createdAt: '2026-12-06T10:00:00+06:00',
      ),
      assistantMessage: ChatMessageModel(
        id: 'a-${_seq++}',
        role: 'assistant',
        content: pending != null
            ? 'Please confirm the details below.'
            : 'Reply for: $content',
        metadata: pending != null && pending.tool != null
            ? {'pending_tool': pending.tool}
            : const {},
        createdAt: '2026-12-06T10:00:01+06:00',
      ),
      pendingAction: pending,
    );
  }

  @override
  Future<ConfirmActionResponseModel> confirmAction(String actionId) async {
    confirmCalls++;
    throw UnimplementedError();
  }
}

class _FakeSpeechEngine implements SpeechEngine {
  void Function(String status)? _onStatus;
  void Function(String recognizedWords, bool isFinal)? _onResult;

  @override
  Future<SpeechInitOutcome> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMsg, bool permanent) onError,
  }) async {
    _onStatus = onStatus;
    return SpeechInitOutcome.ready;
  }

  @override
  Future<List<String>> availableLocaleIds() async => const ['en_US', 'bn_BD'];

  @override
  Future<bool> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {
    _onResult = onResult;
    _onStatus?.call('listening');
    return true;
  }

  @override
  Future<void> stop() async {
    _onStatus?.call('notListening');
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<bool> shouldShowRecordAudioRationale() async => false;

  @override
  Future<bool> openAppSettings() async => true;

  void emitFinalResult(String words) {
    _onResult?.call(words, true);
    _onStatus?.call('done');
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildTestable({
    required _FakeSpeechEngine engine,
    required _FakeAutoSendChatRepository repo,
    bool autoSendEnabled = true,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        sessionProvider.overrideWith(
          () => _FakeSessionNotifier(language: locale.languageCode),
        ),
        chatRepositoryProvider.overrideWithValue(repo),
        speechEngineProvider.overrideWithValue(engine),
        initialVoiceAutoSendProvider.overrideWithValue(autoSendEnabled),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ChatScreen(),
      ),
    );
  }

  group('Voice Auto-Send Countdown Tests', () {
    testWidgets(
        'shows 3-second countdown bar when speech finishes and auto-sends without auto-confirming action',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = _FakeSpeechEngine();
      final repo = _FakeAutoSendChatRepository(
        nextPendingAction: PendingActionModel(
          id: 'act-voice-1',
          title: 'Add Medicine',
          tool: 'add_medicine',
          expiresAt: DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 10))
              .toIso8601String(),
          fields: const [
            PendingActionFieldModel(label: 'Name', value: 'Metformin'),
            PendingActionFieldModel(label: 'Dose', value: '500mg'),
          ],
        ),
      );

      await tester.pumpWidget(buildTestable(engine: engine, repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      engine.emitFinalResult('Add Metformin 500mg at morning');
      await tester.pump();

      expect(find.byKey(const Key('voice_auto_send_bar')), findsOneWidget);
      expect(find.text('Sending… (3s)'), findsOneWidget);
      expect(repo.sentMessages, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sending… (2s)'), findsOneWidget);
      expect(repo.sentMessages, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sending… (1s)'), findsOneWidget);
      expect(repo.sentMessages, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_auto_send_bar')), findsNothing);
      expect(repo.sentMessages, ['Add Metformin 500mg at morning']);
      expect(
        find.byKey(const Key('action_confirmation_card_act-voice-1')),
        findsOneWidget,
      );
      // Never auto-confirms an action.
      expect(repo.confirmCalls, 0);
    });

    testWidgets('tapping Cancel on countdown bar stops auto-send and keeps text editable',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = _FakeSpeechEngine();
      final repo = _FakeAutoSendChatRepository();

      await tester.pumpWidget(buildTestable(engine: engine, repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      engine.emitFinalResult('My sugar is 180 mg/dL');
      await tester.pump();

      expect(find.byKey(const Key('voice_auto_send_bar')), findsOneWidget);
      expect(find.text('Sending… (3s)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('voice_auto_send_cancel_button')));
      await tester.pump();

      expect(find.byKey(const Key('voice_auto_send_bar')), findsNothing);

      // Advance past 3 seconds and ensure nothing was sent.
      await tester.pump(const Duration(seconds: 4));
      expect(repo.sentMessages, isEmpty);

      final field = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(field.controller!.text, 'My sugar is 180 mg/dL');
    });

    testWidgets('does not show countdown bar or auto-send when setting is OFF',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = _FakeSpeechEngine();
      final repo = _FakeAutoSendChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, autoSendEnabled: false),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      engine.emitFinalResult('Hello Sheba AI');
      await tester.pump();

      expect(find.byKey(const Key('voice_auto_send_bar')), findsNothing);
      await tester.pump(const Duration(seconds: 4));
      expect(repo.sentMessages, isEmpty);
    });
  });
}
