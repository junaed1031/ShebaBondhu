import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';

class _FakeUser extends Fake implements User {
  @override
  String get uid => 'patient-slice-4-3';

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
        uid: 'patient-slice-4-3',
        name: 'Rahela Begum',
        role: 'patient',
        language: language,
        consentGiven: true,
      ),
    );
  }
}

class _FakeLocationPermissionService extends LocationPermissionService {
  _FakeLocationPermissionService() : super(client: DeviceGeolocatorClient());

  @override
  Future<LocationCoordinates?> resolveLocationForRequest({
    Future<bool> Function()? onShowExplanation,
  }) async {
    return null;
  }

  @override
  Future<LocationCoordinates?> resolveIfAlreadyGranted() async {
    return null;
  }
}

class _FakeChatRepository extends ChatRepository {
  final List<ChatSessionItemModel> sessions;
  final Map<String, List<ChatMessageModel>> messagesBySession;
  final List<({String content, String? sessionId, String? language})>
      sendCalls = [];
  int _seq = 1;

  _FakeChatRepository({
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
    final resolvedSessionId = sessionId ?? 'session-4-3';
    final userMsg = ChatMessageModel(
      id: 'u-${_seq++}',
      role: 'user',
      content: content,
      createdAt: '2026-12-06T10:00:00+06:00',
    );
    final assistantMsg = ChatMessageModel(
      id: 'a-${_seq++}',
      role: 'assistant',
      content: 'Checked $content against your medicine list.',
      severity: 'green',
      metadata: const {
        'reason_code': 'check_interactions',
        'agent': 'medicine',
        'suggested_action': 'open_medicine_tab',
      },
      createdAt: '2026-12-06T10:00:01+06:00',
    );
    return SendMessageResponseModel(
      sessionId: resolvedSessionId,
      userMessage: userMsg,
      assistantMessage: assistantMsg,
      severity: 'green',
      reasonCode: 'check_interactions',
      agent: 'medicine',
      suggestedAction: 'open_medicine_tab',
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
    required _FakeChatRepository repo,
    Locale locale = const Locale('en'),
    bool withRouter = false,
  }) {
    final overrides = [
      sessionProvider.overrideWith(
        () => _FakeSessionNotifier(language: locale.languageCode),
      ),
      chatRepositoryProvider.overrideWithValue(repo),
      locationPermissionServiceProvider.overrideWithValue(
        _FakeLocationPermissionService(),
      ),
    ];

    if (withRouter) {
      final router = GoRouter(
        initialLocation: '/chat',
        routes: [
          GoRoute(
            path: '/chat',
            builder: (context, state) => const ChatScreen(),
          ),
          GoRoute(
            path: '/medicines',
            builder: (context, state) => const Scaffold(
              body: Center(
                child: Text(
                  'Medicine Tab Destination',
                  key: Key('medicine_tab_destination'),
                ),
              ),
            ),
          ),
        ],
      );
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          routerConfig: router,
        ),
      );
    }

    return ProviderScope(
      key: ValueKey('scope_${locale.languageCode}_${repo.hashCode}'),
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ChatScreen(),
      ),
    );
  }

  group('Slice 4.3 Medicine Chat UI', () {
    test(
        'SendMessageResponseModel.fromJson preserves top-level agent and suggested_action',
        () {
      final res = SendMessageResponseModel.fromJson({
        'session_id': 'sess-1',
        'user_message': {
          'id': 'u-1',
          'role': 'user',
          'content': 'What are my medicines today?',
          'created_at': '2026-12-06T09:00:00+06:00',
        },
        'assistant_message': {
          'id': 'a-1',
          'role': 'assistant',
          'content': 'Today: Metformin 500mg at 08:00.',
          'severity': 'green',
          'metadata': {
            'reason_code': 'fast_path_schedule_today',
          },
          'created_at': '2026-12-06T09:00:01+06:00',
        },
        'severity': 'green',
        'reason_code': 'fast_path_schedule_today',
        'agent': 'medicine',
        'suggested_action': 'open_medicine_tab',
      });

      expect(res.agent, 'medicine');
      expect(res.suggestedAction, 'open_medicine_tab');
      expect(res.assistantMessage.agent, 'medicine');
      expect(res.assistantMessage.suggestedAction, 'open_medicine_tab');
      expect(res.assistantMessage.isMedicineAgent, isTrue);
      expect(res.assistantMessage.suggestsOpenMedicineTab, isTrue);
    });

    testWidgets(
        'renders "From your medicine list" chip only for assistant messages with agent=medicine (EN & BN)',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      for (final locale in [const Locale('en'), const Locale('bn')]) {
        final l10n = lookupAppLocalizations(locale);
        final repo = _FakeChatRepository(
          sessions: const [
            ChatSessionItemModel(
              id: 's-1',
              title: 'Medicine check',
              messageCount: 3,
              updatedAt: '2026-12-06T10:00:00+06:00',
            ),
          ],
          messagesBySession: {
            's-1': const [
              ChatMessageModel(
                id: 'u-1',
                role: 'user',
                content: 'What are my medicines today?',
                metadata: {'agent': 'medicine'},
                createdAt: '2026-12-06T10:00:00+06:00',
              ),
              ChatMessageModel(
                id: 'a-med',
                role: 'assistant',
                content: 'Metformin 500mg at 8:00 AM.',
                severity: 'green',
                metadata: {
                  'agent': 'medicine',
                  'reason_code': 'fast_path_schedule_today',
                },
                createdAt: '2026-12-06T10:00:01+06:00',
              ),
              ChatMessageModel(
                id: 'a-gen',
                role: 'assistant',
                content: 'Remember to drink enough water.',
                severity: 'green',
                metadata: {
                  'agent': 'general',
                  'reason_code': 'general_guidance',
                },
                createdAt: '2026-12-06T10:01:00+06:00',
              ),
            ],
          },
        );

        await tester.pumpWidget(buildTestable(repo: repo, locale: locale));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('medicine_source_chip_a-med')),
          findsOneWidget,
        );
        expect(find.text(l10n.chatFromMedicineList), findsOneWidget);
        expect(
          find.byKey(const Key('medicine_source_chip_a-gen')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('medicine_source_chip_u-1')),
          findsNothing,
        );
      }
    });

    testWidgets(
        'renders "Open Medicine tab" button when suggested_action=open_medicine_tab and navigates to /medicines',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final l10n = lookupAppLocalizations(const Locale('en'));
      final repo = _FakeChatRepository(
        sessions: const [
          ChatSessionItemModel(
            id: 's-nav',
            title: 'Medicines',
            messageCount: 1,
            updatedAt: '2026-12-06T10:00:00+06:00',
          ),
        ],
        messagesBySession: {
          's-nav': const [
            ChatMessageModel(
              id: 'a-nav',
              role: 'assistant',
              content: 'You have Metformin scheduled today.',
              severity: 'green',
              metadata: {
                'agent': 'medicine',
                'suggested_action': 'open_medicine_tab',
                'reason_code': 'fast_path_schedule_today',
              },
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
          ],
        },
      );

      await tester.pumpWidget(
        buildTestable(repo: repo, locale: const Locale('en'), withRouter: true),
      );
      await tester.pumpAndSettle();

      final openBtn =
          find.byKey(const Key('open_medicine_tab_button_a-nav'));
      expect(openBtn, findsOneWidget);
      expect(find.text(l10n.chatOpenMedicineTab), findsOneWidget);

      await tester.tap(openBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('medicine_tab_destination')),
        findsOneWidget,
      );
    });

    testWidgets(
        'interaction answers use neutral info style with info icon and no red or green',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final l10n = lookupAppLocalizations(const Locale('en'));
      final repo = _FakeChatRepository(
        sessions: const [
          ChatSessionItemModel(
            id: 's-inter',
            title: 'Interactions',
            messageCount: 3,
            updatedAt: '2026-12-06T10:00:00+06:00',
          ),
        ],
        messagesBySession: {
          's-inter': const [
            ChatMessageModel(
              id: 'a-fast-inter',
              role: 'assistant',
              content:
                  'Please ask your doctor or pharmacist before combining.',
              severity: 'green',
              metadata: {
                'agent': 'medicine',
                'reason_code': 'fast_path_check_interactions',
                'intent': 'check_interactions',
              },
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            ChatMessageModel(
              id: 'a-tool-inter',
              role: 'assistant',
              content: 'Interaction check note with disclaimer.',
              severity: 'green',
              metadata: {
                'agent': 'medicine',
                'reason_code': 'check_interactions',
              },
              createdAt: '2026-12-06T10:01:01+06:00',
            ),
            ChatMessageModel(
              id: 'a-sched',
              role: 'assistant',
              content: 'Today schedule: Metformin 500mg.',
              severity: 'green',
              metadata: {
                'agent': 'medicine',
                'reason_code': 'fast_path_schedule_today',
              },
              createdAt: '2026-12-06T10:02:01+06:00',
            ),
          ],
        },
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      for (final id in ['a-fast-inter', 'a-tool-inter']) {
        final iconFinder = find.byKey(Key('interaction_info_icon_$id'));
        expect(iconFinder, findsOneWidget);
        final iconWidget = tester.widget<Icon>(iconFinder);
        expect(iconWidget.icon, Icons.info_outline_rounded);
        expect(iconWidget.color, AppColors.light.info);
        expect(iconWidget.color, isNot(AppColors.light.danger));
        expect(iconWidget.color, isNot(AppColors.light.success));

        final bubbleInkWell = find.byKey(Key('message_bubble_$id'));
        final materialWidget = tester.widget<Material>(
          find
              .ancestor(
                of: bubbleInkWell,
                matching: find.byType(Material),
              )
              .first,
        );
        expect(materialWidget.color, AppColors.light.infoContainer);
        expect(materialWidget.color, isNot(AppColors.light.danger));
        expect(materialWidget.color, isNot(AppColors.light.dangerContainer));
        expect(materialWidget.color, isNot(AppColors.light.success));
        expect(materialWidget.color, isNot(AppColors.light.successContainer));
      }

      expect(find.text(l10n.chatInteractionInfoLabel), findsNWidgets(2));
      expect(
        find.byKey(const Key('interaction_info_icon_a-sched')),
        findsNothing,
      );
    });

    testWidgets(
        'quick chip "Check a medicine" opens dialog and sends localized query in EN and BN',
        (WidgetTester tester) async {
      setPhoneViewport(tester);

      final cases = [
        (
          locale: const Locale('en'),
          medicine: 'Aspirin',
          expectedQuery: 'Can I take Aspirin with my medicines?',
        ),
        (
          locale: const Locale('bn'),
          medicine: 'নাপা',
          expectedQuery: 'আমি কি আমার ওষুধের সাথে নাপা খেতে পারব?',
        ),
      ];

      for (final testCase in cases) {
        final l10n = lookupAppLocalizations(testCase.locale);
        final repo = _FakeChatRepository();

        await tester.pumpWidget(
          buildTestable(repo: repo, locale: testCase.locale),
        );
        await tester.pumpAndSettle();

        final chipFinder = find.byKey(const Key('chat_quick_chip_4'));
        expect(chipFinder, findsOneWidget);
        expect(find.text(l10n.chatQuickActionCheckMedicine), findsOneWidget);

        await tester.tap(chipFinder);
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        final submitFinder =
            find.byKey(const Key('check_medicine_submit_button'));
        expect(tester.widget<FilledButton>(submitFinder).onPressed, isNull);

        await tester.enterText(
          find.byKey(const Key('check_medicine_name_input')),
          '  ${testCase.medicine}  ',
        );
        await tester.pump();
        expect(
          tester.widget<FilledButton>(submitFinder).onPressed,
          isNotNull,
        );

        await tester.tap(submitFinder);
        await tester.pumpAndSettle();

        expect(repo.sendCalls, hasLength(1));
        expect(repo.sendCalls.single.content, testCase.expectedQuery);
        expect(
          repo.sendCalls.single.language,
          testCase.locale.languageCode,
        );
      }
    });
  });
}
