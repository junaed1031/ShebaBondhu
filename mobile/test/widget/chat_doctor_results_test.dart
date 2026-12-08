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
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';

class _FakeChatPatientUser extends Fake implements User {
  @override
  String get uid => 'patient-1';
  @override
  String? get email => 'patient@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class _FakeChatPatientSession extends SessionNotifier {
  @override
  SessionState build() {
    return SessionState.authenticated(
      _FakeChatPatientUser(),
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

class _DoctorResultChatRepo extends ChatRepository {
  _DoctorResultChatRepo() : super(apiClient: ApiClient(customDio: Dio()));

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
    return SendMessageResponseModel.fromJson({
      'session_id': 'sess-doc-1',
      'user_message': {
        'id': 'u-doc-1',
        'role': 'user',
        'content': content,
        'created_at': '2026-12-08T10:00:00+06:00',
      },
      'assistant_message': {
        'id': 'a-doc-1',
        'role': 'assistant',
        'content': 'I found 1 verified doctor.',
        'severity': 'green',
        'metadata': {
          'agent': 'doctor',
          'reason_code': 'search_doctors',
        },
        'created_at': '2026-12-08T10:00:01+06:00',
      },
      'severity': 'green',
      'reason_code': 'search_doctors',
      'agent': 'doctor',
      'doctor_results': [
        {
          'id': 'dr-chat-1',
          'name': 'Dr. Nasrin Akter',
          'specialty': 'Medicine',
          'specialty_id': 'medicine',
          'area': 'Dhanmondi',
          'city': 'Dhaka',
          'fee': '800 BDT',
        },
      ],
    });
  }
}

class _FakeChatDoctorProfileRepo extends DoctorRepository {
  _FakeChatDoctorProfileRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<PublicDoctorModel> getDoctorProfile(String doctorId) async {
    return PublicDoctorModel(
      id: doctorId,
      name: 'Dr. Nasrin Akter',
      specialty: 'medicine',
      specialtyEn: 'Medicine',
      specialtyBn: 'মেডিসিন',
      city: 'Dhaka',
      area: 'Dhanmondi',
      chamberAddress: 'Lab Aid Hospital, Dhanmondi',
      consultationFee: '800 BDT',
    );
  }
}

void main() {
  testWidgets(
      'Chat displays doctor_results cards and View profile opens DoctorProfileScreen',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(() => _FakeChatPatientSession()),
          chatRepositoryProvider.overrideWithValue(_DoctorResultChatRepo()),
          doctorRepositoryProvider
              .overrideWithValue(_FakeChatDoctorProfileRepo()),
          geolocatorClientProvider.overrideWithValue(_FakeChatGeoClient()),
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
      'Find a medicine doctor in Dhanmondi',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat_doctor_card_dr-chat-1')), findsOneWidget);
    expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
    expect(find.text('Medicine'), findsOneWidget);
    expect(find.text('Dhanmondi, Dhaka'), findsOneWidget);
    expect(find.text('800 BDT'), findsOneWidget);
    expect(
      find.byKey(const Key('chat_doctor_view_profile_dr-chat-1')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('chat_doctor_view_profile_dr-chat-1')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Doctor Profile'), findsOneWidget);
    expect(find.text('Lab Aid Hospital, Dhanmondi'), findsOneWidget);
  });

  testWidgets(
      'Chat renders doctor_results from loaded session message metadata',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final historyRepo = _HistoryDoctorResultChatRepo();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(() => _FakeChatPatientSession()),
          chatRepositoryProvider.overrideWithValue(historyRepo),
          doctorRepositoryProvider
              .overrideWithValue(_FakeChatDoctorProfileRepo()),
          geolocatorClientProvider.overrideWithValue(_FakeChatGeoClient()),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('bn'),
          home: ChatScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat_doctor_card_dr-hist-1')), findsOneWidget);
    expect(find.text('Dr. Karim Ahmed'), findsOneWidget);
    expect(find.text('হৃদরোগ (কার্ডিওলজি)'), findsOneWidget);
    expect(find.text('Gulshan, ঢাকা'), findsOneWidget);
    expect(find.text('১,২০০ টাকা'), findsOneWidget);
    expect(find.text('প্রোফাইল দেখুন'), findsOneWidget);
  });
}

class _HistoryDoctorResultChatRepo extends ChatRepository {
  _HistoryDoctorResultChatRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    return const ChatSessionListResponseModel(
      sessions: [
        ChatSessionItemModel(
          id: 'sess-hist-1',
          title: 'Heart doctor',
          messageCount: 1,
          updatedAt: '2026-12-08T10:00:00+06:00',
        ),
      ],
    );
  }

  @override
  Future<ChatMessageListResponseModel> getSessionMessages(
    String sessionId, {
    int limit = 50,
    String? cursor,
  }) async {
    return ChatMessageListResponseModel(
      sessionId: sessionId,
      messages: [
        ChatMessageModel.fromJson({
          'id': 'a-hist-1',
          'role': 'assistant',
          'content': 'ডাক্তারদের তালিকা:',
          'severity': 'green',
          'metadata': {
            'agent': 'doctor',
            'reason_code': 'search_doctors',
            'doctor_results': [
              {
                'id': 'dr-hist-1',
                'name': 'Dr. Karim Ahmed',
                'specialty': 'হৃদরোগ (কার্ডিওলজি)',
                'specialty_id': 'cardiology',
                'area': 'Gulshan',
                'city': 'Dhaka',
                'fee': '1200 BDT',
              },
            ],
          },
          'created_at': '2026-12-08T10:00:01+06:00',
        }),
      ],
    );
  }
}
