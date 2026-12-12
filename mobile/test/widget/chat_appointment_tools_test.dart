import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';

class _FakeChatUser extends Fake implements User {
  @override
  String get uid => 'patient-1';
  @override
  String? get email => 'patient@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class _FakeChatSessionNotifier extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakeChatUser(),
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

class _FakeChatGeoClient implements GeolocatorClient {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationCoordinates?> getLastKnownPosition() async => null;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
}

class _FakeChatRepo extends ChatRepository {
  final List<String> confirmCalls = [];
  int _msgSeq = 0;

  _FakeChatRepo() : super(apiClient: ApiClient(customDio: Dio()));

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
    _msgSeq++;
    final lower = content.toLowerCase();
    if (lower.contains('book')) {
      return SendMessageResponseModel(
        sessionId: 'sess-1',
        userMessage: ChatMessageModel(
          id: 'u-$_msgSeq',
          role: 'user',
          content: content,
          createdAt: '2026-12-08T10:00:00+06:00',
        ),
        assistantMessage: ChatMessageModel(
          id: 'a-$_msgSeq',
          role: 'assistant',
          content: 'Please confirm your appointment request:',
          severity: 'green',
          metadata: const {'agent': 'doctor'},
          createdAt: '2026-12-08T10:00:01+06:00',
        ),
        agent: 'doctor',
        pendingAction: const PendingActionModel(
          id: 'act-appt-1',
          title: 'Request Appointment',
          tool: 'request_appointment',
          fields: [
            PendingActionFieldModel(label: 'Doctor', value: 'Dr. Nasrin Akter'),
            PendingActionFieldModel(label: 'Date', value: '2026-12-10'),
            PendingActionFieldModel(label: 'Time preference', value: 'Morning'),
            PendingActionFieldModel(label: 'Reason', value: 'High sugar'),
            PendingActionFieldModel(
              label: 'Health summary sharing',
              value: 'Off',
            ),
          ],
          warnings: ['Health summary sharing: Off'],
          expiresAt: '2026-12-08T10:10:00+06:00',
        ),
      );
    }

    return SendMessageResponseModel(
      sessionId: 'sess-1',
      userMessage: ChatMessageModel(
        id: 'u-$_msgSeq',
        role: 'user',
        content: content,
        createdAt: '2026-12-08T10:01:00+06:00',
      ),
      assistantMessage: ChatMessageModel(
        id: 'a-$_msgSeq',
        role: 'assistant',
        content:
            'Upcoming appointments:\nDr. Nasrin Akter - 2026-12-10 (Morning) [Requested]',
        severity: 'green',
        metadata: const {
          'agent': 'doctor',
          'reason_code': 'list_appointments',
        },
        createdAt: '2026-12-08T10:01:01+06:00',
      ),
      agent: 'doctor',
      reasonCode: 'list_appointments',
    );
  }

  @override
  Future<ConfirmActionResponseModel> confirmAction(String actionId) async {
    confirmCalls.add(actionId);
    return ConfirmActionResponseModel(
      actionId: actionId,
      status: 'confirmed',
      sessionId: 'sess-1',
      result: const ActionResultModel(
        message: 'Appointment requested with Dr. Nasrin Akter for 2026-12-10.',
      ),
      assistantMessage: const ChatMessageModel(
        id: 'a-confirm-1',
        role: 'assistant',
        content: 'Appointment requested with Dr. Nasrin Akter for 2026-12-10.',
        severity: 'green',
        metadata: {
          'action_id': 'act-appt-1',
          'action_status': 'confirmed',
          'tool': 'request_appointment',
        },
        createdAt: '2026-12-08T10:00:05+06:00',
      ),
    );
  }
}

class _StubMedicineRepo extends MedicineRepository {
  _StubMedicineRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async =>
      const [];

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async =>
      const TodayDosesResponseModel(
        date: '2026-12-08',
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

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async =>
      const WeeklyAdherenceResponseModel(days: [], averagePct: 100);
}

class _StubReadingRepo extends ReadingRepository {
  _StubReadingRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async =>
      const ReadingListResponseModel(readings: [], trend: null);
}

void main() {
  testWidgets(
    'Chat renders request_appointment via ActionConfirmationCard and list_appointments as text',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final chatRepo = _FakeChatRepo();
      final fixedNow = DateTime.utc(2026, 12, 8, 4, 0); // 10:00 +06:00

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(() => _FakeChatSessionNotifier()),
            chatRepositoryProvider.overrideWithValue(chatRepo),
            chatClockProvider.overrideWithValue(() => fixedNow),
            geolocatorClientProvider.overrideWithValue(_FakeChatGeoClient()),
            medicineRepositoryProvider.overrideWithValue(_StubMedicineRepo()),
            readingRepositoryProvider.overrideWithValue(_StubReadingRepo()),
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

      // 1. Send booking message -> stages ActionConfirmationCard
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Book Dr. Nasrin',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('action_confirmation_card_act-appt-1')),
        findsOneWidget,
      );
      expect(find.text('Request Appointment'), findsOneWidget);
      expect(find.text('Health summary sharing: Off'), findsOneWidget);
      expect(
        find.byKey(const Key('action_edit_button_act-appt-1')),
        findsNothing,
      );

      // Confirm card
      await tester.tap(
        find.byKey(const Key('action_confirm_button_act-appt-1')),
      );
      await tester.pumpAndSettle();
      expect(chatRepo.confirmCalls, equals(['act-appt-1']));
      expect(
        find.text(
          'Appointment requested with Dr. Nasrin Akter for 2026-12-10.',
        ),
        findsOneWidget,
      );

      // 2. Ask to list appointments -> renders as text
      await tester.enterText(
        find.byKey(const Key('chat_input_field')),
        'Show my appointments',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('chat_send_button')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          'Dr. Nasrin Akter - 2026-12-10 (Morning) [Requested]',
        ),
        findsOneWidget,
      );
    },
  );
}
