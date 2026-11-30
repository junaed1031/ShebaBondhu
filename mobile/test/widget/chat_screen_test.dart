import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';

class FakeChatUser extends Fake implements User {
  @override
  String get uid => 'patient-chat-1';

  @override
  String? get email => 'patient@example.com';

  @override
  bool get emailVerified => true;

  @override
  List<UserInfo> get providerData => [];
}

class FakeChatSessionNotifier extends SessionNotifier {
  final String language;

  FakeChatSessionNotifier({this.language = 'en'});

  @override
  SessionState build() {
    return SessionState.authenticated(
      FakeChatUser(),
      UserModel(
        uid: 'patient-chat-1',
        name: 'Rahela Begum',
        role: 'patient',
        language: language,
        consentGiven: true,
      ),
    );
  }
}

class FakeChatRepository extends ChatRepository {
  List<ChatSessionItemModel> sessions;
  final Map<String, List<ChatMessageModel>> messagesBySession;
  final List<({String content, String? sessionId, String? language})>
      sendCalls = [];
  final List<Object> queuedSendErrors = [];
  Object? getSessionsError;
  Completer<SendMessageResponseModel>? pendingSendCompleter;
  int _msgSeq = 1;

  FakeChatRepository({
    List<ChatSessionItemModel>? sessions,
    Map<String, List<ChatMessageModel>>? messagesBySession,
  })  : sessions = sessions ?? [],
        messagesBySession = messagesBySession ?? {},
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    if (getSessionsError != null) {
      throw getSessionsError!;
    }
    return ChatSessionListResponseModel(sessions: List.of(sessions));
  }

  @override
  Future<ChatMessageListResponseModel> getSessionMessages(
    String sessionId, {
    int limit = 50,
    String? cursor,
  }) async {
    return ChatMessageListResponseModel(
      sessionId: sessionId,
      messages: List.of(messagesBySession[sessionId] ?? const []),
    );
  }

  @override
  Future<SendMessageResponseModel> sendMessage({
    required String content,
    String? sessionId,
    String? language,
    LocationCoordinates? location,
  }) async {
    sendCalls.add((content: content, sessionId: sessionId, language: language));

    if (pendingSendCompleter != null) {
      return pendingSendCompleter!.future;
    }

    if (queuedSendErrors.isNotEmpty) {
      throw queuedSendErrors.removeAt(0);
    }

    final resolvedSessionId = sessionId ?? 'session-new-1';
    final userMsg = ChatMessageModel(
      id: 'u-${_msgSeq++}',
      role: 'user',
      content: content,
      createdAt: '2026-11-30T10:00:00+06:00',
    );
    final assistantMsg = ChatMessageModel(
      id: 'a-${_msgSeq++}',
      role: 'assistant',
      content: 'Guidance reply for: $content',
      createdAt: '2026-11-30T10:00:02+06:00',
    );

    final list = messagesBySession.putIfAbsent(resolvedSessionId, () => []);
    list.addAll([userMsg, assistantMsg]);

    if (sessionId == null) {
      sessions.insert(
        0,
        ChatSessionItemModel(
          id: resolvedSessionId,
          title: content.length > 40 ? content.substring(0, 40) : content,
          messageCount: list.length,
          updatedAt: '2026-11-30T10:00:02+06:00',
        ),
      );
    }

    return SendMessageResponseModel(
      sessionId: resolvedSessionId,
      userMessage: userMsg,
      assistantMessage: assistantMsg,
    );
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
    required FakeChatRepository repo,
    Locale locale = const Locale('en'),
    DateTime Function()? clock,
  }) {
    return ProviderScope(
      overrides: [
        sessionProvider.overrideWith(
          () => FakeChatSessionNotifier(language: locale.languageCode),
        ),
        chatRepositoryProvider.overrideWithValue(repo),
        if (clock != null) chatClockProvider.overrideWithValue(clock),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ChatScreen(),
      ),
    );
  }

  group('ChatScreen Bubble List & Localization Tests', () {
    testWidgets(
        'opens latest session on launch, aligns user right & assistant left, renders plain text & Bangla',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository(
        sessions: [
          const ChatSessionItemModel(
            id: 'session-latest',
            title: 'আমার মাথা ঘুরছে',
            messageCount: 2,
            updatedAt: '2026-11-30T10:05:00+06:00',
          ),
          const ChatSessionItemModel(
            id: 'session-older',
            title: 'Older session',
            messageCount: 2,
            updatedAt: '2026-11-29T09:00:00+06:00',
          ),
        ],
        messagesBySession: {
          'session-latest': const [
            ChatMessageModel(
              id: 'm1',
              role: 'user',
              content: 'আমার সকাল থেকে মাথা ঘুরছে',
              createdAt: '2026-11-30T10:04:00+06:00',
            ),
            ChatMessageModel(
              id: 'm2',
              role: 'assistant',
              content: '**Plain text** # বিশ্রাম নিন এবং পানি খান।',
              createdAt: '2026-11-30T10:05:00+06:00',
            ),
          ],
        },
      );

      await tester.pumpWidget(
        buildTestable(repo: repo, locale: const Locale('bn')),
      );
      await tester.pumpAndSettle();

      // Disclaimer in Bangla
      expect(find.byKey(const Key('chat_disclaimer_banner')), findsOneWidget);
      expect(
        find.text(
          'এটি স্বাস্থ্য পরামর্শ, রোগ নির্ণয় নয়। জরুরি অবস্থায় ৯৯৯ নম্বরে কল করুন।',
        ),
        findsOneWidget,
      );

      // User bubble aligned right, assistant bubble aligned left
      final userAlign = tester.widget<Align>(
        find.byKey(const Key('message_bubble_align_m1')),
      );
      final assistantAlign = tester.widget<Align>(
        find.byKey(const Key('message_bubble_align_m2')),
      );
      expect(userAlign.alignment, Alignment.centerRight);
      expect(assistantAlign.alignment, Alignment.centerLeft);

      // Plain text rendered literally (no markdown parsing)
      expect(find.text('আমার সকাল থেকে মাথা ঘুরছে'), findsOneWidget);
      expect(
        find.text('**Plain text** # বিশ্রাম নিন এবং পানি খান।'),
        findsOneWidget,
      );

      // Bangla counter digits
      expect(find.text('০/১০০০'), findsOneWidget);
    });

    testWidgets(
        'opens empty new chat when no sessions exist and shows permanent English disclaimer',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository();

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
      expect(find.text('Ask Sheba AI'), findsOneWidget);
      expect(
        find.text(
          'This is guidance, not a diagnosis. In an emergency call 999.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows load error state and retries loading sessions',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository()
        ..getSessionsError = Exception('Initial load failed');

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_load_error_state')), findsOneWidget);
      expect(find.byKey(const Key('chat_disclaimer_banner')), findsOneWidget);

      repo.getSessionsError = null;
      await tester.tap(find.byKey(const Key('chat_load_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_load_error_state')), findsNothing);
      expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
    });

    testWidgets('shows typing indicator while waiting and copies on long-press',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedText = args['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final completer = Completer<SendMessageResponseModel>();
      final repo = FakeChatRepository()..pendingSendCompleter = completer;

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Mild headache since morning',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pump();

      // Typing indicator visible while awaiting LLM
      expect(find.byKey(const Key('chat_typing_indicator')), findsOneWidget);
      expect(find.text('Sheba AI is typing...'), findsOneWidget);

      completer.complete(
        const SendMessageResponseModel(
          sessionId: 'session-1',
          userMessage: ChatMessageModel(
            id: 'u-copy',
            role: 'user',
            content: 'Mild headache since morning',
            createdAt: '2026-11-30T10:00:00+06:00',
          ),
          assistantMessage: ChatMessageModel(
            id: 'a-copy',
            role: 'assistant',
            content: 'Please rest and drink water.',
            createdAt: '2026-11-30T10:00:01+06:00',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_typing_indicator')), findsNothing);
      expect(find.text('Please rest and drink water.'), findsOneWidget);

      // Long-press assistant bubble to copy
      await tester.longPress(find.byKey(const Key('message_bubble_a-copy')));
      await tester.pumpAndSettle();

      expect(copiedText, 'Please rest and drink water.');
      expect(find.text('Message copied'), findsOneWidget);
    });
  });

  group('ChatScreen Retry & Error Behaviour Tests', () {
    testWidgets(
        '503 LLM_UNAVAILABLE keeps text in input, shows Retry, and retry never duplicates messages',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository()
        ..queuedSendErrors.addAll([
          const ApiException(
            code: 'LLM_UNAVAILABLE',
            message: 'AI assistant is temporarily unavailable',
            statusCode: 503,
          ),
          const ApiException(
            code: 'LLM_UNAVAILABLE',
            message: 'AI assistant is temporarily unavailable',
            statusCode: 503,
          ),
        ]);

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      const prompt = 'What should I eat for high sugar?';
      await tester.enterText(find.byKey(const Key('chat_input_field')), prompt);
      await tester.pump();

      // 1st attempt fails with 503 LLM_UNAVAILABLE
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_error_banner')), findsOneWidget);
      expect(find.byKey(const Key('chat_retry_button')), findsOneWidget);
      expect(
        find.text(
          'AI assistant is temporarily unavailable. Please try again later.',
        ),
        findsOneWidget,
      );
      // Input field retains unsent message and no bubble was added
      final field1 = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(field1.controller!.text, prompt);
      expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
      expect(repo.sendCalls.length, 1);

      // 2nd attempt via Retry also fails -> still no duplicate bubbles
      await tester.tap(find.byKey(const Key('chat_retry_button')));
      await tester.pumpAndSettle();

      expect(field1.controller!.text, prompt);
      expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
      expect(repo.sendCalls.length, 2);

      // 3rd attempt via Retry succeeds -> clears input and adds exactly 1 user + 1 assistant bubble
      await tester.tap(find.byKey(const Key('chat_retry_button')));
      await tester.pumpAndSettle();

      expect(repo.sendCalls.length, 3);
      expect(find.byKey(const Key('chat_error_banner')), findsNothing);
      expect(field1.controller!.text, isEmpty);
      expect(find.text(prompt), findsOneWidget);
      expect(find.text('Guidance reply for: $prompt'), findsOneWidget);
    });

    testWidgets(
        'network error keeps message in input and retries without duplication',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository()
        ..queuedSendErrors.add(
          const ApiException(
            code: 'NETWORK_ERROR',
            message: 'Socket timeout',
          ),
        );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      const prompt = 'Check my dizziness';
      await tester.enterText(find.byKey(const Key('chat_input_field')), prompt);
      await tester.pump();

      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_error_banner')), findsOneWidget);
      expect(
        find.text('No internet connection. Please try again.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chat_retry_button')), findsOneWidget);

      final field = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(field.controller!.text, prompt);

      await tester.tap(find.byKey(const Key('chat_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_error_banner')), findsNothing);
      expect(field.controller!.text, isEmpty);
      expect(find.text(prompt), findsOneWidget);
      expect(find.text('Guidance reply for: $prompt'), findsOneWidget);
    });

    testWidgets(
        '429 RATE_LIMITED shows friendly daily limit message and disables input until tomorrow',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      var currentNow = DateTime.utc(2026, 11, 30, 8, 0); // 14:00 +06:00
      final repo = FakeChatRepository()
        ..queuedSendErrors.add(
          const ApiException(
            code: 'RATE_LIMITED',
            message: 'Daily limit reached',
            statusCode: 429,
          ),
        );

      await tester.pumpWidget(
        buildTestable(repo: repo, clock: () => currentNow),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'One more question',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_rate_limit_banner')), findsOneWidget);
      expect(
        find.text(
          "You have reached today's chat limit. Please try again tomorrow.",
        ),
        findsOneWidget,
      );

      final disabledField = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(disabledField.enabled, isFalse);

      final sendBtn = tester.widget<IconButton>(
        find.byKey(const Key('chat_send_button')),
      );
      expect(sendBtn.onPressed, isNull);

      // Verify state unlocks once Dhaka midnight passes (next day)
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatScreen)),
      );
      final chatState = container.read(chatProvider).value!;
      expect(chatState.isRateLimitedAt(currentNow), isTrue);

      currentNow = DateTime.utc(2026, 11, 30, 18, 1); // 00:01 next day +06:00
      expect(chatState.isRateLimitedAt(currentNow), isFalse);
    });

    testWidgets(
        '503 LLM_NOT_CONFIGURED shows generic service not available without Retry',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository()
        ..queuedSendErrors.add(
          const ApiException(
            code: 'LLM_NOT_CONFIGURED',
            message: 'AI assistant is not configured',
            statusCode: 503,
          ),
        );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Hello Sheba AI',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_error_banner')), findsOneWidget);
      expect(
        find.text('Service is currently not available.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chat_retry_button')), findsNothing);
    });
  });

  group('ChatScreen Character Counter & Sessions Tests', () {
    testWidgets(
        'character counter updates live, disables send on blank, and enforces 1000 max',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository();

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      // Initially 0/1000 and Send disabled
      expect(find.text('0/1000'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chat_send_button')))
            .onPressed,
        isNull,
      );

      // Whitespace-only keeps Send disabled
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        '   \n  ',
      );
      await tester.pump();
      expect(find.text('6/1000'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chat_send_button')))
            .onPressed,
        isNull,
      );

      // Normal multi-line text updates counter and enables Send
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Line 1\nLine 2',
      );
      await tester.pump();
      expect(find.text('13/1000'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chat_send_button')))
            .onPressed,
        isNotNull,
      );

      // Entering >1000 characters is truncated to 1000 by maxLength enforcement
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'a' * 1005,
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(field.controller!.text.length, 1000);
      expect(find.text('1000/1000'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('chat_send_button')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets(
        'session list opens from app bar, loads tapped session, and New chat opens empty chat',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeChatRepository(
        sessions: [
          const ChatSessionItemModel(
            id: 'session-latest',
            title: 'Latest consultation',
            messageCount: 2,
            updatedAt: '2026-11-30T10:00:00+06:00',
          ),
          const ChatSessionItemModel(
            id: 'session-old',
            title: 'Previous sugar check',
            messageCount: 2,
            updatedAt: '2026-11-28T09:30:00+06:00',
          ),
        ],
        messagesBySession: {
          'session-latest': const [
            ChatMessageModel(
              id: 'ml1',
              role: 'user',
              content: 'Latest user message',
              createdAt: '2026-11-30T10:00:00+06:00',
            ),
          ],
          'session-old': const [
            ChatMessageModel(
              id: 'mo1',
              role: 'user',
              content: 'Old session message',
              createdAt: '2026-11-28T09:30:00+06:00',
            ),
          ],
        },
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Latest user message'), findsOneWidget);

      // Open session list from AppBar action
      await tester.tap(find.byKey(const Key('chat_sessions_action')));
      await tester.pumpAndSettle();

      expect(find.text('Chat History'), findsOneWidget);
      expect(find.text('Latest consultation'), findsOneWidget);
      expect(find.text('Previous sugar check'), findsOneWidget);

      // Tap older session -> loads its messages
      await tester.tap(find.byKey(const Key('chat_session_tile_session-old')));
      await tester.pumpAndSettle();

      expect(find.text('Old session message'), findsOneWidget);

      // Open session list and tap New chat
      await tester.tap(find.byKey(const Key('chat_sessions_action')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_chat_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
      expect(find.text('Old session message'), findsNothing);
    });
  });
}
