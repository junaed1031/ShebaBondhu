import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/screens/add_medicine_screen.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';
import 'package:sheba_bondhu/features/readings/screens/add_reading_screen.dart';

class _FakePatientUser extends Fake implements User {
  @override
  String get uid => 'patient-card-1';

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
      _FakePatientUser(),
      UserModel(
        uid: 'patient-card-1',
        name: 'Rahela Begum',
        role: 'patient',
        language: language,
        consentGiven: true,
      ),
    );
  }
}

class _FakeActionChatRepository extends ChatRepository {
  final List<SendMessageResponseModel> queuedSendResponses;
  final List<String> sentMessages = [];
  final List<String> confirmCalls = [];
  final List<String> cancelCalls = [];

  Completer<ConfirmActionResponseModel>? confirmCompleter;
  ConfirmActionResponseModel? nextConfirmResponse;
  Object? nextConfirmError;

  CancelActionResponseModel? nextCancelResponse;
  Object? nextCancelError;

  _FakeActionChatRepository({
    List<SendMessageResponseModel>? queuedSendResponses,
  })  : queuedSendResponses = queuedSendResponses ?? [],
        super(apiClient: ApiClient(customDio: Dio()));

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
    if (queuedSendResponses.isNotEmpty) {
      return queuedSendResponses.removeAt(0);
    }
    return SendMessageResponseModel(
      sessionId: sessionId ?? 'sess-1',
      userMessage: ChatMessageModel(
        id: 'u-${sentMessages.length}',
        role: 'user',
        content: content,
        createdAt: '2026-12-06T10:00:00+06:00',
      ),
      assistantMessage: ChatMessageModel(
        id: 'a-${sentMessages.length}',
        role: 'assistant',
        content: 'Reply for: $content',
        createdAt: '2026-12-06T10:00:01+06:00',
      ),
    );
  }

  @override
  Future<ConfirmActionResponseModel> confirmAction(String actionId) async {
    confirmCalls.add(actionId);
    if (confirmCompleter != null) {
      return confirmCompleter!.future;
    }
    if (nextConfirmError != null) {
      throw nextConfirmError!;
    }
    return nextConfirmResponse!;
  }

  @override
  Future<CancelActionResponseModel> cancelAction(String actionId) async {
    cancelCalls.add(actionId);
    if (nextCancelError != null) {
      throw nextCancelError!;
    }
    return nextCancelResponse ??
        CancelActionResponseModel(
          actionId: actionId,
          status: 'cancelled',
          sessionId: 'sess-1',
          assistantMessage: const ChatMessageModel(
            id: 'a-cancelled',
            role: 'assistant',
            content: 'Okay, I cancelled that change.',
            severity: 'green',
            createdAt: '2026-12-06T10:02:00+06:00',
          ),
        );
  }
}

class _FakeMedicineRepository extends MedicineRepository {
  int getMedicinesCalls = 0;
  int getTodayDosesCalls = 0;
  final List<Map<String, dynamic>> addedMedicines = [];

  _FakeMedicineRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    getMedicinesCalls++;
    return const [];
  }

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    getTodayDosesCalls++;
    return const TodayDosesResponseModel(
      date: '2026-12-06',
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

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    return const WeeklyAdherenceResponseModel(days: []);
  }

  @override
  Future<MedicineModel> addMedicine(Map<String, dynamic> data) async {
    addedMedicines.add(Map<String, dynamic>.from(data));
    return MedicineModel(
      id: 'med-new-1',
      name: data['name'] as String? ?? '',
      dose: data['dose'] as String? ?? '',
      frequency: data['frequency'] as String? ?? 'once',
      times: (data['times'] as List<dynamic>).map((e) => e.toString()).toList(),
      instructions: data['instructions'] as String?,
      startDate: data['start_date'] as String? ?? '2026-12-06',
      isActive: true,
    );
  }
}

class _FakeReadingRepository extends ReadingRepository {
  int getReadingsCalls = 0;
  final List<Map<String, dynamic>> addedReadings = [];

  _FakeReadingRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    getReadingsCalls++;
    return const ReadingListResponseModel(readings: [], trend: null);
  }

  @override
  Future<ReadingModel> addReading(Map<String, dynamic> payload) async {
    addedReadings.add(Map<String, dynamic>.from(payload));
    return ReadingModel(
      id: 'read-new-1',
      type: payload['type'] as String? ?? 'sugar',
      value: (payload['value'] as num?)?.toDouble(),
      unit: payload['unit'] as String? ?? 'mmol/L',
      systolic: payload['systolic'] as int?,
      diastolic: payload['diastolic'] as int?,
      context: payload['context'] as String?,
      measuredAt: payload['measured_at'] as String? ?? '2026-12-06T10:00:00+06:00',
      createdAt: '2026-12-06T10:00:00+06:00',
      severity: 'green',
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

  final fixedNow = DateTime.utc(2026, 12, 6, 4, 0, 0);

  Widget buildTestable({
    required _FakeActionChatRepository chatRepo,
    _FakeMedicineRepository? medRepo,
    _FakeReadingRepository? readingRepo,
    DateTime Function()? clock,
    Locale locale = const Locale('en'),
    bool withRouter = false,
  }) {
    final effectiveMedRepo = medRepo ?? _FakeMedicineRepository();
    final effectiveReadingRepo = readingRepo ?? _FakeReadingRepository();

    final overrides = [
      sessionProvider.overrideWith(
        () => _FakeSessionNotifier(language: locale.languageCode),
      ),
      chatRepositoryProvider.overrideWithValue(chatRepo),
      medicineRepositoryProvider.overrideWithValue(effectiveMedRepo),
      readingRepositoryProvider.overrideWithValue(effectiveReadingRepo),
      chatClockProvider.overrideWithValue(clock ?? () => fixedNow),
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
            path: '/medicine/add',
            builder: (context, state) {
              final extra = state.extra as AddMedicineRouteArgs?;
              return AddMedicineScreen(
                medicineToEdit: extra?.medicineToEdit,
                prefill: extra?.prefill,
                onSaved: extra?.onSaved,
              );
            },
          ),
          GoRoute(
            path: '/medicine/edit',
            builder: (context, state) {
              final extra = state.extra as AddMedicineRouteArgs?;
              return AddMedicineScreen(
                medicineToEdit: extra?.medicineToEdit,
                prefill: extra?.prefill,
                onSaved: extra?.onSaved,
              );
            },
          ),
          GoRoute(
            path: '/readings/add',
            builder: (context, state) {
              final extra = state.extra as AddReadingRouteArgs?;
              return AddReadingScreen(
                initialType: extra?.initialType,
                prefill: extra?.prefill,
                onSaved: extra?.onSaved,
              );
            },
          ),
        ],
      );
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          routerConfig: router,
        ),
      );
    }

    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ChatScreen(),
      ),
    );
  }

  Future<void> sendChatMessage(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('chat_input_field')), text);
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pump();
  }

  group('ActionConfirmationCard Rendering & Lifecycle Tests', () {
    testWidgets(
        'renders medicine confirmation card with fields, neutral warning, time left, yes/no hint, and >=48dp buttons',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Add Metformin 500mg morning and night',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Please review the details below.',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-med-1',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt: fixedNow
                  .add(const Duration(minutes: 9, seconds: 30))
                  .toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Metformin'),
                PendingActionFieldModel(label: 'Dose', value: '500mg'),
                PendingActionFieldModel(
                  label: 'Times',
                  value: '08:00 (suggested), 21:00 (suggested)',
                ),
              ],
              warnings: const ['Change only if your doctor told you to'],
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestable(chatRepo: chatRepo));
      await tester.pumpAndSettle();

      await sendChatMessage(tester, 'Add Metformin 500mg morning and night');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('action_confirmation_card_act-med-1')),
        findsOneWidget,
      );
      expect(find.text('Add Medicine'), findsOneWidget);
      expect(find.text('Name:'), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('Dose:'), findsOneWidget);
      expect(find.text('500mg'), findsOneWidget);
      // Converted to 12-hour AM/PM format
      expect(find.text('8:00 AM (suggested), 9:00 PM (suggested)'), findsOneWidget);
      expect(
        find.byKey(const Key('action_card_warning_act-med-1_0')),
        findsOneWidget,
      );
      expect(
        find.text('Change only if your doctor told you to'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('action_card_time_left_act-med-1')),
        findsOneWidget,
      );
      expect(find.text('9m 30s left'), findsOneWidget);
      expect(find.text('You can also say yes or no'), findsOneWidget);

      final confirmBtn = find.byKey(const Key('action_confirm_button_act-med-1'));
      final editBtn = find.byKey(const Key('action_edit_button_act-med-1'));
      final cancelBtn = find.byKey(const Key('action_cancel_button_act-med-1'));
      expect(confirmBtn, findsOneWidget);
      expect(editBtn, findsOneWidget);
      expect(cancelBtn, findsOneWidget);

      expect(tester.getSize(confirmBtn).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(editBtn).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(cancelBtn).height, greaterThanOrEqualTo(48));
    });

    testWidgets('renders reading confirmation card and hides Edit for mark_dose_taken',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'My sugar is 7.2 mmol/L fasting',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Please review your reading.',
              metadata: {'pending_tool': 'record_reading'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-read-1',
              title: 'Record Health Reading',
              tool: 'record_reading',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Type', value: 'Blood Sugar'),
                PendingActionFieldModel(label: 'Value', value: '7.2 mmol/L'),
                PendingActionFieldModel(label: 'Context', value: 'Fasting'),
              ],
            ),
          ),
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u2',
              role: 'user',
              content: 'I took Metformin',
              createdAt: '2026-12-06T10:01:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a2',
              role: 'assistant',
              content: 'Confirm marking dose taken?',
              metadata: {'pending_tool': 'mark_dose_taken'},
              createdAt: '2026-12-06T10:01:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-dose-1',
              title: 'Mark Dose Taken',
              tool: 'mark_dose_taken',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Medicine', value: 'Metformin'),
                PendingActionFieldModel(label: 'Scheduled time', value: '8:00 AM'),
              ],
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestable(chatRepo: chatRepo));
      await tester.pumpAndSettle();

      // Reading card shows Edit
      await sendChatMessage(tester, 'My sugar is 7.2 mmol/L fasting');
      await tester.pumpAndSettle();
      expect(find.text('Record Health Reading'), findsOneWidget);
      expect(find.text('7.2 mmol/L'), findsOneWidget);
      expect(
        find.byKey(const Key('action_edit_button_act-read-1')),
        findsOneWidget,
      );

      // Non-edit tool hides Edit
      await sendChatMessage(tester, 'I took Metformin');
      await tester.pumpAndSettle();
      expect(find.text('Mark Dose Taken'), findsOneWidget);
      expect(
        find.byKey(const Key('action_edit_button_act-dose-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('action_confirm_button_act-dose-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('action_cancel_button_act-dose-1')),
        findsOneWidget,
      );
    });

    testWidgets(
        'Confirm shows loading state, appends assistant bubble, disables buttons, refreshes medicine/reading providers, and shows RED emergency card',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final confirmCompleter = Completer<ConfirmActionResponseModel>();
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Record BP 195/125',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Confirm this blood pressure reading?',
              metadata: {'pending_tool': 'record_reading'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-red-1',
              title: 'Record Health Reading',
              tool: 'record_reading',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Type', value: 'Blood Pressure'),
                PendingActionFieldModel(label: 'Reading', value: '195/125 mmHg'),
              ],
            ),
          ),
        ],
      )..confirmCompleter = confirmCompleter;

      final medRepo = _FakeMedicineRepository();
      final readingRepo = _FakeReadingRepository();

      await tester.pumpWidget(
        buildTestable(
          chatRepo: chatRepo,
          medRepo: medRepo,
          readingRepo: readingRepo,
        ),
      );
      await tester.pumpAndSettle();

      // Watch medicine & reading providers so invalidation triggers a fetch
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatScreen)),
      );
      await container.read(medicineListProvider.future);
      await container.read(todayDosesProvider.future);
      await container.read(healthSnapshotProvider.future);
      final initialMedCalls = medRepo.getMedicinesCalls;
      final initialDoseCalls = medRepo.getTodayDosesCalls;
      final initialReadingCalls = readingRepo.getReadingsCalls;

      await sendChatMessage(tester, 'Record BP 195/125');
      await tester.pumpAndSettle();

      // Tap Confirm -> loading state & disabled buttons
      await tester.tap(find.byKey(const Key('action_confirm_button_act-red-1')));
      await tester.pump();

      expect(chatRepo.confirmCalls, ['act-red-1']);
      expect(find.text('Saving...'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('action_confirm_button_act-red-1')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('action_cancel_button_act-red-1')),
            )
            .onPressed,
        isNull,
      );

      // Complete with RED severity
      confirmCompleter.complete(
        const ConfirmActionResponseModel(
          actionId: 'act-red-1',
          status: 'confirmed',
          sessionId: 'sess-1',
          result: ActionResultModel(
            message: 'Recorded blood pressure: 195/125 mmHg. Please call 999.',
          ),
          assistantMessage: ChatMessageModel(
            id: 'a-confirmed-red',
            role: 'assistant',
            content: 'Recorded blood pressure: 195/125 mmHg. Please call 999.',
            severity: 'red',
            metadata: {'action_id': 'act-red-1', 'action_status': 'confirmed'},
            createdAt: '2026-12-06T10:00:05+06:00',
          ),
          severity: 'red',
          showEmergencyActions: true,
          guardianNotified: true,
          hasGuardians: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Recorded blood pressure: 195/125 mmHg. Please call 999.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('action_card_confirmed_banner_act-red-1')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('emergency_red_card')), findsOneWidget);
      expect(find.text('Your guardian has been notified'), findsOneWidget);

      // Verify providers refreshed immediately
      await container.read(medicineListProvider.future);
      await container.read(todayDosesProvider.future);
      await container.read(healthSnapshotProvider.future);
      expect(medRepo.getMedicinesCalls, greaterThan(initialMedCalls));
      expect(medRepo.getTodayDosesCalls, greaterThan(initialDoseCalls));
      expect(readingRepo.getReadingsCalls, greaterThan(initialReadingCalls));
    });

    testWidgets(
        'Cancel button calls cancel endpoint and ACTION_EXPIRED / ACTION_ALREADY_DONE disable buttons',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Add Napa 500mg',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Confirm adding Napa?',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-cancel-1',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Napa'),
                PendingActionFieldModel(label: 'Dose', value: '500mg'),
              ],
            ),
          ),
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u2',
              role: 'user',
              content: 'Add Napa again',
              createdAt: '2026-12-06T10:01:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a2',
              role: 'assistant',
              content: 'Confirm adding Napa again?',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:01:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-exp-api',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Napa'),
                PendingActionFieldModel(label: 'Dose', value: '500mg'),
              ],
            ),
          ),
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u3',
              role: 'user',
              content: 'Add Ace 500mg',
              createdAt: '2026-12-06T10:02:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a3',
              role: 'assistant',
              content: 'Confirm adding Ace?',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:02:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-done-api',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Ace'),
                PendingActionFieldModel(label: 'Dose', value: '500mg'),
              ],
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestable(chatRepo: chatRepo));
      await tester.pumpAndSettle();

      // 1. Cancel endpoint
      await sendChatMessage(tester, 'Add Napa 500mg');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('action_cancel_button_act-cancel-1')));
      await tester.pumpAndSettle();
      expect(chatRepo.cancelCalls, ['act-cancel-1']);
      expect(find.text('Okay, I cancelled that change.'), findsOneWidget);
      expect(
        find.byKey(const Key('action_card_cancelled_banner_act-cancel-1')),
        findsOneWidget,
      );

      // 2. ACTION_EXPIRED from API
      chatRepo.nextConfirmError = const ApiException(
        code: 'ACTION_EXPIRED',
        message: 'Action has expired',
        statusCode: 409,
      );
      await sendChatMessage(tester, 'Add Napa again');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action_confirm_button_act-exp-api')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('action_card_expired_banner_act-exp-api')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('action_confirm_button_act-exp-api')),
            )
            .onPressed,
        isNull,
      );

      // 3. ACTION_ALREADY_DONE from API
      chatRepo.nextConfirmError = const ApiException(
        code: 'ACTION_ALREADY_DONE',
        message: 'Action already done',
        statusCode: 409,
      );
      await sendChatMessage(tester, 'Add Ace 500mg');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action_confirm_button_act-done-api')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('action_card_already_done_banner_act-done-api')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('action_confirm_button_act-done-api')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('live countdown expiry disables buttons and shows expired message',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Add Napa 500mg',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Confirm adding Napa?',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-exp-timer',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt:
                  fixedNow.add(const Duration(seconds: 2)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Napa'),
              ],
            ),
          ),
        ],
      );

      await tester.pumpWidget(buildTestable(chatRepo: chatRepo));
      await tester.pumpAndSettle();

      await sendChatMessage(tester, 'Add Napa 500mg');
      await tester.pump();

      expect(find.text('2s left'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('1s left'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      expect(
        find.byKey(const Key('action_card_expired_banner_act-exp-timer')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('action_confirm_button_act-exp-timer')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets(
        'Edit opens prefilled AddMedicineScreen and saving cancels pending action; Edit opens prefilled AddReadingScreen',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final medRepo = _FakeMedicineRepository();
      final readingRepo = _FakeReadingRepository();
      final chatRepo = _FakeActionChatRepository(
        queuedSendResponses: [
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u1',
              role: 'user',
              content: 'Add Metformin 500mg',
              createdAt: '2026-12-06T10:00:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a1',
              role: 'assistant',
              content: 'Confirm adding Metformin?',
              metadata: {'pending_tool': 'add_medicine'},
              createdAt: '2026-12-06T10:00:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-edit-med',
              title: 'Add Medicine',
              tool: 'add_medicine',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Name', value: 'Metformin'),
                PendingActionFieldModel(label: 'Dose', value: '500mg'),
                PendingActionFieldModel(
                  label: 'Times',
                  value: '8:00 AM (suggested), 9:00 PM (suggested)',
                ),
                PendingActionFieldModel(
                  label: 'Instructions',
                  value: 'After meal',
                ),
              ],
            ),
          ),
          SendMessageResponseModel(
            sessionId: 'sess-1',
            userMessage: const ChatMessageModel(
              id: 'u2',
              role: 'user',
              content: 'Record sugar 7.2 mmol/L',
              createdAt: '2026-12-06T10:05:00+06:00',
            ),
            assistantMessage: const ChatMessageModel(
              id: 'a2',
              role: 'assistant',
              content: 'Confirm recording sugar?',
              metadata: {'pending_tool': 'record_reading'},
              createdAt: '2026-12-06T10:05:01+06:00',
            ),
            pendingAction: PendingActionModel(
              id: 'act-edit-read',
              title: 'Record Health Reading',
              tool: 'record_reading',
              expiresAt:
                  fixedNow.add(const Duration(minutes: 10)).toIso8601String(),
              fields: const [
                PendingActionFieldModel(label: 'Type', value: 'Blood Sugar'),
                PendingActionFieldModel(label: 'Value', value: '7.2 mmol/L'),
                PendingActionFieldModel(label: 'Context', value: 'Fasting'),
              ],
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        buildTestable(
          chatRepo: chatRepo,
          medRepo: medRepo,
          readingRepo: readingRepo,
          withRouter: true,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Edit medicine flow
      await sendChatMessage(tester, 'Add Metformin 500mg');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('action_edit_button_act-edit-med')));
      await tester.pumpAndSettle();

      expect(find.byType(AddMedicineScreen), findsOneWidget);
      final nameField = tester.widget<TextFormField>(
        find.byKey(const Key('medicine_name_field')),
      );
      final doseField = tester.widget<TextFormField>(
        find.byKey(const Key('medicine_dose_field')),
      );
      expect(nameField.controller!.text, 'Metformin');
      expect(doseField.controller!.text, '500mg');

      await tester.tap(find.byKey(const Key('medicine_save_button')));
      await tester.pumpAndSettle();

      expect(medRepo.addedMedicines.length, 1);
      expect(medRepo.addedMedicines.first['name'], 'Metformin');
      expect(chatRepo.cancelCalls, contains('act-edit-med'));
      expect(find.byType(ChatScreen), findsOneWidget);

      // Let the "Medicine saved" SnackBar dismiss before pushing AddReadingScreen.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 2. Edit reading flow
      await sendChatMessage(tester, 'Record sugar 7.2 mmol/L');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('action_edit_button_act-edit-read')));
      await tester.pumpAndSettle();

      expect(find.byType(AddReadingScreen), findsOneWidget);
      final sugarField = tester.widget<TextFormField>(
        find.byKey(const Key('sugar_value_field')),
      );
      expect(sugarField.controller!.text, '7.2');

      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(readingRepo.addedReadings.length, 1);
      expect(readingRepo.addedReadings.first['value'], 7.2);
      expect(readingRepo.addedReadings.first['unit'], 'mmol/L');
      expect(chatRepo.cancelCalls, contains('act-edit-read'));
    });

    testWidgets(
        'quick chips show action examples (first 3 populate input, 4th sends) and input hint shows example sentence',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final chatRepo = _FakeActionChatRepository();

      await tester.pumpWidget(buildTestable(chatRepo: chatRepo));
      await tester.pumpAndSettle();

      final inputField = tester.widget<TextField>(
        find.byKey(const Key('chat_input_field')),
      );
      expect(
        inputField.decoration?.hintText,
        'Ask or try: "My fasting sugar is 7.2 mmol/L"',
      );

      expect(find.text('Add a medicine'), findsOneWidget);
      expect(find.text('Record sugar'), findsOneWidget);
      expect(find.text('I took my medicine'), findsOneWidget);
      expect(find.text("Today's medicines"), findsOneWidget);

      // First chip inserts example into input without sending
      await tester.tap(find.byKey(const Key('chat_quick_chip_0')));
      await tester.pump();
      expect(
        inputField.controller!.text,
        'Add Metformin 500mg at 8:00 AM and 9:00 PM after meal',
      );
      expect(chatRepo.sentMessages, isEmpty);

      // Second chip inserts sugar example without sending
      await tester.tap(find.byKey(const Key('chat_quick_chip_1')));
      await tester.pump();
      expect(inputField.controller!.text, 'My fasting sugar is 7.2 mmol/L');
      expect(chatRepo.sentMessages, isEmpty);

      // Third chip inserts took-medicine example without sending
      await tester.tap(find.byKey(const Key('chat_quick_chip_2')));
      await tester.pump();
      expect(inputField.controller!.text, 'I took my morning medicine');
      expect(chatRepo.sentMessages, isEmpty);

      // Fourth chip ("Today's medicines") sends query immediately
      await tester.tap(find.byKey(const Key('chat_quick_chip_3')));
      await tester.pumpAndSettle();
      expect(chatRepo.sentMessages, ['What are my medicines for today?']);
    });
  });
}
