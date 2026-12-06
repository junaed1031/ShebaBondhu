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

class _FakeVoiceUser extends Fake implements User {
  @override
  String get uid => 'patient-voice-1';

  @override
  String? get email => 'patient@example.com';

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class _FakeVoiceSessionNotifier extends SessionNotifier {
  final String language;

  _FakeVoiceSessionNotifier({this.language = 'en'});

  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakeVoiceUser(),
      UserModel(
        uid: 'patient-voice-1',
        name: 'Rahela Begum',
        role: 'patient',
        language: language,
        consentGiven: true,
      ),
    );
  }
}

class _FakeVoiceChatRepository extends ChatRepository {
  final List<String> sentMessages = [];
  int _seq = 1;

  _FakeVoiceChatRepository() : super(apiClient: ApiClient(customDio: Dio()));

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
    return SendMessageResponseModel(
      sessionId: sessionId ?? 'session-voice-1',
      userMessage: ChatMessageModel(
        id: 'u-${_seq++}',
        role: 'user',
        content: content,
        createdAt: '2026-11-30T10:00:00+06:00',
      ),
      assistantMessage: ChatMessageModel(
        id: 'a-${_seq++}',
        role: 'assistant',
        content: 'Reply for: $content',
        createdAt: '2026-11-30T10:00:01+06:00',
      ),
    );
  }
}

class FakeSpeechEngine implements SpeechEngine {
  SpeechInitOutcome initializeOutcome;
  List<String> locales;
  bool rationale;
  bool listenReturnValue;

  int initializeCalls = 0;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  int openSettingsCalls = 0;
  String? lastListenLocaleId;

  void Function(String status)? _onStatus;
  void Function(String errorMsg, bool permanent)? _onError;
  void Function(String recognizedWords, bool isFinal)? _onResult;

  FakeSpeechEngine({
    this.initializeOutcome = SpeechInitOutcome.ready,
    this.locales = const ['en_US', 'bn_BD'],
    this.rationale = false,
    this.listenReturnValue = true,
  });

  @override
  Future<SpeechInitOutcome> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMsg, bool permanent) onError,
  }) async {
    initializeCalls++;
    _onStatus = onStatus;
    _onError = onError;
    return initializeOutcome;
  }

  @override
  Future<List<String>> availableLocaleIds() async => locales;

  @override
  Future<bool> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {
    listenCalls++;
    lastListenLocaleId = localeId;
    _onResult = onResult;
    if (listenReturnValue) {
      _onStatus?.call('listening');
    }
    return listenReturnValue;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _onStatus?.call('notListening');
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
  }

  @override
  Future<bool> shouldShowRecordAudioRationale() async => rationale;

  @override
  Future<bool> openAppSettings() async {
    openSettingsCalls++;
    return true;
  }

  void emitResult(String words, {bool isFinal = false}) {
    _onResult?.call(words, isFinal);
    if (isFinal) {
      _onStatus?.call('done');
    }
  }

  void emitError(String errorMsg, {bool permanent = true}) {
    _onError?.call(errorMsg, permanent);
  }

  void emitStatus(String status) {
    _onStatus?.call(status);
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
    required FakeSpeechEngine engine,
    required _FakeVoiceChatRepository repo,
    Locale locale = const Locale('en'),
    String? sessionLanguage,
    bool autoSendEnabled = false,
  }) {
    return ProviderScope(
      overrides: [
        sessionProvider.overrideWith(
          () => _FakeVoiceSessionNotifier(
            language: sessionLanguage ?? locale.languageCode,
          ),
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

  group('ChatScreen Voice Input Widget Tests', () {
    testWidgets(
        'mic button sits next to send button; tap starts listening with pulse + live partial text; tap stops without auto-send; user edits and sends',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(locales: const ['en_US', 'bn_BD']);
      final repo = _FakeVoiceChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, locale: const Locale('bn')),
      );
      await tester.pumpAndSettle();

      final micFinder = find.byKey(const Key('chat_voice_button'));
      final sendFinder = find.byKey(const Key('chat_send_button'));
      expect(micFinder, findsOneWidget);
      expect(sendFinder, findsOneWidget);
      expect(
        tester.getCenter(micFinder).dx,
        lessThan(tester.getCenter(sendFinder).dx),
      );

      // Tap mic to start listening
      await tester.tap(micFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(engine.initializeCalls, 1);
      expect(engine.listenCalls, 1);
      expect(engine.lastListenLocaleId, 'bn_BD');
      expect(find.byKey(const Key('voice_listening_indicator')), findsOneWidget);
      expect(find.byKey(const Key('voice_pulse_ring')), findsOneWidget);

      // Live partial result appears in input field and NEVER auto-sends
      engine.emitResult('আমার মাথা', isFinal: false);
      await tester.pump(const Duration(milliseconds: 150));

      final inputField = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(inputField.controller!.text, 'আমার মাথা');
      expect(repo.sentMessages, isEmpty);

      // Updated partial result updates input field
      engine.emitResult('আমার মাথা ঘুরছে', isFinal: false);
      await tester.pump(const Duration(milliseconds: 150));
      expect(inputField.controller!.text, 'আমার মাথা ঘুরছে');
      expect(repo.sentMessages, isEmpty);

      // Tap mic again to stop listening -> text remains editable, never auto-sent
      await tester.tap(micFinder);
      await tester.pumpAndSettle();

      expect(engine.stopCalls, 1);
      expect(find.byKey(const Key('voice_listening_indicator')), findsNothing);
      expect(find.byKey(const Key('voice_pulse_ring')), findsNothing);
      expect(inputField.controller!.text, 'আমার মাথা ঘুরছে');
      expect(repo.sentMessages, isEmpty);

      // User reviews & edits before manually tapping Send
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'আমার সকাল থেকে মাথা ঘুরছে',
      );
      await tester.pump();
      await tester.tap(sendFinder);
      await tester.pumpAndSettle();

      expect(repo.sentMessages, ['আমার সকাল থেকে মাথা ঘুরছে']);
      expect(inputField.controller!.text, isEmpty);
    });

    testWidgets('appends dictated words to existing typed text without erasing',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(locales: const ['en_US', 'bn_BD']);
      final repo = _FakeVoiceChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Hello',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(engine.lastListenLocaleId, 'en_US');
      engine.emitResult('doctor please help', isFinal: true);
      await tester.pumpAndSettle();

      final inputField = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(inputField.controller!.text, 'Hello doctor please help');
      expect(repo.sentMessages, isEmpty);
    });

    testWidgets(
        'shows Bangla unavailable message and falls back to typing in both en and bn',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(locales: const ['en_US']);
      final repo = _FakeVoiceChatRepository();

      // Verify exact English message in ARB
      await tester.pumpWidget(
        buildTestable(
          engine: engine,
          repo: repo,
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatScreen)),
      );
      await container.read(voiceInputProvider.notifier).toggleListening(
            appLanguage: 'bn',
            onWords: (_) {},
            onFallbackToTyping: () {},
          );
      await tester.pumpAndSettle();

      expect(
        find.text('Bangla voice input is not available on this phone, please type'),
        findsOneWidget,
      );
      expect(engine.listenCalls, 0);

      // Verify Bangla UI message & typing fallback when app locale is bn
      await tester.pumpWidget(
        buildTestable(
          engine: FakeSpeechEngine(locales: const ['en_US']),
          repo: repo,
          locale: const Locale('bn'),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_feedback_banner')), findsOneWidget);
      expect(
        find.text(
          'এই ফোনে বাংলা ভয়েস ইনপুট সমর্থিত নয়, অনুগ্রহ করে টাইপ করুন',
        ),
        findsOneWidget,
      );

      final inputField = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(inputField.enabled, isTrue);

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'টাইপ করে পাঠালাম',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(repo.sentMessages, ['টাইপ করে পাঠালাম']);
    });

    testWidgets('handles permission denied without Open Settings button',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(
        initializeOutcome: SpeechInitOutcome.permissionDenied,
        rationale: true,
      );
      final repo = _FakeVoiceChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_feedback_banner')), findsOneWidget);
      expect(
        find.text(
          'Microphone permission was denied. Please allow microphone access or type your message.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('voice_open_settings_button')), findsNothing);
    });

    testWidgets(
        'handles permanently denied permission and offers Open Settings',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(
        initializeOutcome: SpeechInitOutcome.permissionDenied,
        rationale: false,
      );
      final repo = _FakeVoiceChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_feedback_banner')), findsOneWidget);
      expect(
        find.text(
          'Microphone permission is turned off. Open Settings to allow microphone access, or type your message.',
        ),
        findsOneWidget,
      );
      final settingsBtn = find.byKey(const Key('voice_open_settings_button'));
      expect(settingsBtn, findsOneWidget);

      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      expect(engine.openSettingsCalls, 1);

      // Typing still works
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Typed after denial',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();
      expect(repo.sentMessages, ['Typed after denial']);
    });

    testWidgets('handles no speech detected and generic recognition errors',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final engine = FakeSpeechEngine(locales: const ['en_US']);
      final repo = _FakeVoiceChatRepository();

      await tester.pumpWidget(
        buildTestable(engine: engine, repo: repo, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      // No speech detected
      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      engine.emitError('error_speech_timeout');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_listening_indicator')), findsNothing);
      expect(
        find.text(
          'No speech detected. Tap the microphone to try again, or type your message.',
        ),
        findsOneWidget,
      );

      // Generic error
      await tester.tap(find.byKey(const Key('chat_voice_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      engine.emitError('error_network');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('voice_listening_indicator')), findsNothing);
      expect(
        find.text(
          'Voice input could not complete. Please try again or type your message.',
        ),
        findsOneWidget,
      );

      // Dismiss feedback banner
      await tester.tap(find.byKey(const Key('voice_feedback_dismiss_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice_feedback_banner')), findsNothing);
    });
  });
}
