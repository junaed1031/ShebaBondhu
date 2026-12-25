import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_screen.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_tab_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_repository.dart';
import 'package:sheba_bondhu/features/pdf/providers/pdf_provider.dart';

class _FakeUser extends Fake implements User {
  @override
  final String uid;
  _FakeUser(this.uid);
  @override
  String? get email => 'user@test.com';
  @override
  bool get emailVerified => true;
  @override
  List<UserInfo> get providerData => [];
}

class _FakeSessionNotifier extends SessionNotifier {
  final UserModel profile;
  _FakeSessionNotifier(this.profile);
  @override
  SessionState build() =>
      SessionState.authenticated(_FakeUser(profile.uid), profile);
}

const _patientProfile = UserModel(
  uid: 'patient-1',
  name: 'Rahela Begum',
  role: 'patient',
  language: 'en',
  consentGiven: true,
);

const _approvedDoctorProfile = UserModel(
  uid: 'doc-1',
  name: 'Dr. Karim',
  role: 'doctor',
  language: 'en',
  consentGiven: true,
  specialty: 'medicine',
  bmdcNumber: 'A-12345',
  verificationStatus: 'approved',
);

const _pendingDoctorProfile = UserModel(
  uid: 'doc-2',
  name: 'Dr. Pending',
  role: 'doctor',
  language: 'en',
  consentGiven: true,
  specialty: 'medicine',
  bmdcNumber: 'A-99999',
  verificationStatus: 'pending',
);

class _FakeGeoClient implements GeolocatorClient {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationCoordinates?> getLastKnownPosition() async => null;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
}

class _FakePdfRepository extends PdfRepository {
  final List<({String language, int days, String? note})> patientCalls = [];
  final List<({String appointmentId, String? language, int days})> doctorCalls =
      [];
  Object? nextError;
  Completer<SummaryPdfDocument>? pendingCompleter;

  _FakePdfRepository() : super(apiClient: ApiClient(customDio: Dio()));

  SummaryPdfDocument get _sampleDoc => SummaryPdfDocument(
        bytes: Uint8List.fromList('%PDF-1.4 sample'.codeUnits),
        filename: 'ShebaBondhu_Summary_2026-12-24.pdf',
      );

  @override
  Future<SummaryPdfDocument> generateDoctorSummary({
    required String language,
    int days = kDefaultSummaryPdfDays,
    String? note,
  }) async {
    patientCalls.add((language: language, days: days, note: note));
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    return _sampleDoc;
  }

  @override
  Future<SummaryPdfDocument> getAppointmentSummaryPdf(
    String appointmentId, {
    String? language,
    int days = kDefaultSummaryPdfDays,
  }) async {
    doctorCalls.add(
      (appointmentId: appointmentId, language: language, days: days),
    );
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    return _sampleDoc;
  }
}

class _FakePdfActions implements PdfActionsDelegate {
  final List<String> sharedFilenames = [];
  final List<String> printedFilenames = [];

  @override
  Future<bool> printPdf(Uint8List bytes, String filename) async {
    printedFilenames.add(filename);
    return true;
  }

  @override
  Future<bool> sharePdf(Uint8List bytes, String filename) async {
    sharedFilenames.add(filename);
    return true;
  }
}

class _FakeChatRepo extends ChatRepository {
  final List<SendMessageResponseModel> queuedResponses;

  _FakeChatRepo({List<SendMessageResponseModel>? queuedResponses})
      : queuedResponses = queuedResponses ?? [],
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async =>
      const ChatSessionListResponseModel(sessions: []);

  @override
  Future<SendMessageResponseModel> sendMessage({
    required String content,
    String? sessionId,
    String? language,
    LocationCoordinates? location,
  }) async {
    return queuedResponses.removeAt(0);
  }
}

class _FakeDoctorRepo extends DoctorRepository {
  _FakeDoctorRepo() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async =>
      const DoctorSearchResponseModel(doctors: []);

  @override
  Future<PublicDoctorModel> getDoctorProfile(String doctorId) async =>
      PublicDoctorModel(
        id: doctorId,
        name: 'Dr. Nasrin Akter',
        specialty: 'diabetes_endocrinology',
        specialtyEn: 'Diabetes & Endocrinology',
        city: 'Dhaka',
        area: 'Dhanmondi',
      );
}

class _FakeApptRepo extends AppointmentRepository {
  AppointmentModel appointment;
  _FakeApptRepo(this.appointment)
      : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<AppointmentModel> getAppointment(String appointmentId) async =>
      appointment;

  @override
  Future<AppointmentListResponseModel> listAppointments({
    String? status,
    int limit = 50,
    String? cursor,
  }) async =>
      AppointmentListResponseModel(appointments: [appointment]);

  @override
  Future<AppointmentModel> updateSummaryPermission(
    String appointmentId, {
    required bool allowSummary,
  }) async {
    appointment = appointment.copyWith(allowSummary: allowSummary);
    return appointment;
  }
}

class _EmptyRxRepo extends PrescriptionRepository {
  _EmptyRxRepo() : super(apiClient: ApiClient(customDio: Dio()));
  @override
  Future<PrescriptionListResponseModel> listPrescriptions({
    String? status,
    int limit = 20,
    String? cursor,
  }) async =>
      const PrescriptionListResponseModel(prescriptions: []);
}

Widget _fakePreviewBuilder(BuildContext context, SummaryPdfDocument doc) {
  return Center(
    key: const Key('fake_pdf_preview_canvas'),
    child: Text('Preview: ${doc.filename}'),
  );
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('Doctor summary bottom sheet & PDF preview', () {
    testWidgets(
      'Doctor tab opens summary sheet, validates >500 chars, handles 403/429/503 PDF_BUSY/network errors, shows loading state, and opens preview with Share/Print',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final pdfRepo = _FakePdfRepository();
        final pdfActions = _FakePdfActions();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider
                  .overrideWith(() => _FakeSessionNotifier(_patientProfile)),
              doctorRepositoryProvider.overrideWithValue(_FakeDoctorRepo()),
              pdfRepositoryProvider.overrideWithValue(pdfRepo),
              pdfActionsProvider.overrideWithValue(pdfActions),
              pdfPreviewBuilderProvider.overrideWithValue(_fakePreviewBuilder),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorTabScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('doctor_tab_summary_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('doctor_summary_sheet')), findsOneWidget);
        expect(find.text('Language: English'), findsOneWidget);
        expect(
          find.textContaining('This PDF contains your health information'),
          findsOneWidget,
        );
        expect(find.text('0/500'), findsOneWidget);

        // Default period is 14 days
        final chip14 = tester.widget<ChoiceChip>(
          find.byKey(const Key('summary_period_chip_14')),
        );
        expect(chip14.selected, isTrue);

        // > 500 chars shows validation error and blocks API call
        await tester.enterText(
          find.byKey(const Key('summary_note_field')),
          'a' * 501,
        );
        await tester.pump();
        expect(find.text('501/500'), findsOneWidget);

        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Note must be at most 500 characters.'),
          findsOneWidget,
        );
        expect(pdfRepo.patientCalls, isEmpty);

        // Enter valid note and select 30 days
        await tester.tap(find.byKey(const Key('summary_period_chip_30')));
        await tester.enterText(
          find.byKey(const Key('summary_note_field')),
          'Feeling dizzy after lunch',
        );
        await tester.pump();
        expect(find.text('25/500'), findsOneWidget);

        // 403 error
        pdfRepo.nextError = const ApiException(
          code: 'FORBIDDEN',
          message: 'forbidden',
          statusCode: 403,
        );
        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('You do not have permission to view this summary.'),
          findsOneWidget,
        );

        // 429 error
        pdfRepo.nextError = const ApiException(
          code: 'RATE_LIMITED',
          message: 'rate limited',
          statusCode: 429,
        );
        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'You have created too many PDFs recently. Please wait a while and try again.',
          ),
          findsOneWidget,
        );

        // 503 PDF_BUSY error
        pdfRepo.nextError = const ApiException(
          code: 'PDF_BUSY',
          message: 'busy',
          statusCode: 503,
        );
        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'The PDF service is busy right now. Please try again in a moment.',
          ),
          findsOneWidget,
        );

        // Network error
        pdfRepo.nextError = const ApiException(
          code: 'NETWORK_ERROR',
          message: 'offline',
        );
        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'No internet connection or the request timed out. Please try again.',
          ),
          findsOneWidget,
        );

        // Loading progress state then preview with Share & Print
        final completer = Completer<SummaryPdfDocument>();
        pdfRepo.pendingCompleter = completer;
        await tester.tap(find.byKey(const Key('summary_create_pdf_button')));
        await tester.pump();
        expect(find.text('Creating PDF...'), findsOneWidget);

        completer.complete(
          SummaryPdfDocument(
            bytes: Uint8List.fromList('%PDF-1.4 ok'.codeUnits),
            filename: 'ShebaBondhu_Summary_2026-12-24.pdf',
          ),
        );
        await tester.pumpAndSettle();

        expect(pdfRepo.patientCalls.last.days, 30);
        expect(pdfRepo.patientCalls.last.language, 'en');
        expect(pdfRepo.patientCalls.last.note, 'Feeling dizzy after lunch');
        expect(
          find.byKey(const Key('fake_pdf_preview_canvas')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('pdf_preview_share_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pdf_preview_print_button')));
        await tester.pumpAndSettle();
        expect(
          pdfActions.sharedFilenames,
          equals(['ShebaBondhu_Summary_2026-12-24.pdf']),
        );
        expect(
          pdfActions.printedFilenames,
          equals(['ShebaBondhu_Summary_2026-12-24.pdf']),
        );
      },
    );
  });

  group('Chat open_summary_pdf action, doctor cards with reasons, and Yellow card', () {
    testWidgets(
      'open_summary_pdf opens prefilled summary sheet from ChatScreen and app bar has Doctor summary button',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final chatRepo = _FakeChatRepo(
          queuedResponses: [
            SendMessageResponseModel.fromJson({
              'session_id': 's-pdf-1',
              'user_message': {
                'id': 'u-1',
                'role': 'user',
                'content': 'Prepare a 7 day summary',
                'created_at': '2026-12-24T10:00:00+06:00',
              },
              'assistant_message': {
                'id': 'a-1',
                'role': 'assistant',
                'content': 'Your summary is ready to open.',
                'severity': 'green',
                'metadata': {'agent': 'doctor'},
                'created_at': '2026-12-24T10:00:01+06:00',
              },
              'severity': 'green',
              'action': {
                'type': 'open_summary_pdf',
                'days': 7,
                'note': 'Bring recent fasting sugar',
              },
            }),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider
                  .overrideWith(() => _FakeSessionNotifier(_patientProfile)),
              chatRepositoryProvider.overrideWithValue(chatRepo),
              geolocatorClientProvider.overrideWithValue(_FakeGeoClient()),
              pdfRepositoryProvider.overrideWithValue(_FakePdfRepository()),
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

        expect(
          find.byKey(const Key('chat_doctor_summary_action')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('chat_input_field')),
          'Prepare a 7 day summary',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('doctor_summary_sheet')), findsOneWidget);
        final chip7 = tester.widget<ChoiceChip>(
          find.byKey(const Key('summary_period_chip_7')),
        );
        expect(chip7.selected, isTrue);
        final noteField = tester.widget<TextField>(
          find.byKey(const Key('summary_note_field')),
        );
        expect(noteField.controller?.text, 'Bring recent fasting sugar');
      },
    );

    testWidgets(
      'yellow card with doctor_suggestions renders Suggested doctors with reason, View profile, Request appointment, and Doctor summary',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final chatRepo = _FakeChatRepo(
          queuedResponses: [
            SendMessageResponseModel.fromJson({
              'session_id': 's-yel-1',
              'user_message': {
                'id': 'u-y1',
                'role': 'user',
                'content': 'My sugar stays high',
                'created_at': '2026-12-24T10:00:00+06:00',
              },
              'assistant_message': {
                'id': 'a-y1',
                'role': 'assistant',
                'content': 'Consider consulting a doctor.',
                'severity': 'yellow',
                'metadata': {'agent': 'triage'},
                'created_at': '2026-12-24T10:00:01+06:00',
              },
              'severity': 'yellow',
              'suggest_doctor': true,
              'doctor_suggestions': [
                {
                  'id': 'dr-sug-1',
                  'name': 'Dr. Nasrin Akter',
                  'specialty': 'Diabetes & Endocrinology',
                  'specialty_id': 'diabetes_endocrinology',
                  'area': 'Dhanmondi',
                  'city': 'Dhaka',
                  'fee': '800 BDT',
                  'reason': 'Matches your recorded diabetes',
                },
              ],
            }),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider
                  .overrideWith(() => _FakeSessionNotifier(_patientProfile)),
              chatRepositoryProvider.overrideWithValue(chatRepo),
              doctorRepositoryProvider.overrideWithValue(_FakeDoctorRepo()),
              geolocatorClientProvider.overrideWithValue(_FakeGeoClient()),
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
          'My sugar stays high',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('yellow_suggested_doctors_section')),
          findsOneWidget,
        );
        expect(find.text('Suggested doctors'), findsOneWidget);
        expect(
          find.byKey(const Key('chat_doctor_reason_dr-sug-1')),
          findsOneWidget,
        );
        expect(find.text('Matches your recorded diabetes'), findsOneWidget);
        expect(
          find.byKey(const Key('chat_doctor_view_profile_dr-sug-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_doctor_request_appointment_dr-sug-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('yellow_doctor_summary_button')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('find_doctor_button')), findsNothing);

        // Request appointment button opens AppointmentRequestScreen
        await tester.ensureVisible(
          find.byKey(const Key('chat_doctor_request_appointment_dr-sug-1')),
        );
        await tester.tap(
          find.byKey(const Key('chat_doctor_request_appointment_dr-sug-1')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Request Appointment'), findsOneWidget);
      },
    );
  });

  group('Patient & Doctor Appointment Detail summary controls', () {
    testWidgets(
      'Patient AppointmentDetailScreen shows On/Off status and 12-hour summary_last_viewed_at',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final apptWithView = const AppointmentModel(
          id: 'appt-p-1',
          doctorId: 'doc-1',
          doctorName: 'Dr. Nasrin Akter',
          specialty: 'medicine',
          status: 'confirmed',
          preferredDate: '2026-12-25',
          scheduledAt: '2026-12-25T10:30:00+06:00',
          reason: 'Follow-up',
          allowSummary: true,
          summaryLastViewedAt: '2026-12-24T14:35:00+06:00',
          createdAt: '2026-12-24T10:00:00+06:00',
          updatedAt: '2026-12-24T10:00:00+06:00',
        );
        final repo = _FakeApptRepo(apptWithView);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appointmentRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: AppointmentDetailScreen(appointmentId: 'appt-p-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Doctor can see your summary: On'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('appointment_detail_summary_last_viewed')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Last viewed by the doctor:'),
          findsOneWidget,
        );
        expect(
          find.textContaining('2:35 PM'),
          findsOneWidget,
        );

        // Toggle Off updates text to Off
        await tester.tap(
          find.byKey(const Key('appointment_detail_summary_switch')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Doctor can see your summary: Off'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'DoctorAppointmentDetailScreen shows Patient summary button only when approved, confirmed, and shared; handles SUMMARY_NOT_ALLOWED and downloads preview',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        AppointmentModel makeAppt({
          required String status,
          required bool allowSummary,
        }) =>
            AppointmentModel(
              id: 'appt-d-1',
              doctorId: 'doc-1',
              doctorName: 'Dr. Karim',
              patientId: 'p-1',
              patientName: 'Rahela Begum',
              patientAge: 62,
              patientGender: 'female',
              status: status,
              preferredDate: '2026-12-25',
              scheduledAt: '2026-12-25T10:30:00+06:00',
              reason: 'High sugar',
              allowSummary: allowSummary,
              createdAt: '2026-12-24T10:00:00+06:00',
              updatedAt: '2026-12-24T10:00:00+06:00',
            );

        // Case 1: confirmed + allowSummary=false -> hidden + "Not shared by the patient"
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              sessionProvider.overrideWith(
                () => _FakeSessionNotifier(_approvedDoctorProfile),
              ),
              appointmentRepositoryProvider.overrideWithValue(
                _FakeApptRepo(makeAppt(status: 'confirmed', allowSummary: false)),
              ),
              prescriptionRepositoryProvider.overrideWithValue(_EmptyRxRepo()),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorAppointmentDetailScreen(appointmentId: 'appt-d-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
          findsNothing,
        );
        expect(find.text('Not shared by the patient'), findsOneWidget);

        // Case 2: completed + allowSummary=true -> hidden
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('completed_case'),
            overrides: [
              sessionProvider.overrideWith(
                () => _FakeSessionNotifier(_approvedDoctorProfile),
              ),
              appointmentRepositoryProvider.overrideWithValue(
                _FakeApptRepo(makeAppt(status: 'completed', allowSummary: true)),
              ),
              prescriptionRepositoryProvider.overrideWithValue(_EmptyRxRepo()),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorAppointmentDetailScreen(appointmentId: 'appt-d-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
          findsNothing,
        );

        // Case 3: pending doctor + confirmed + allowSummary=true -> hidden
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('pending_doctor_case'),
            overrides: [
              sessionProvider.overrideWith(
                () => _FakeSessionNotifier(_pendingDoctorProfile),
              ),
              appointmentRepositoryProvider.overrideWithValue(
                _FakeApptRepo(makeAppt(status: 'confirmed', allowSummary: true)),
              ),
              prescriptionRepositoryProvider.overrideWithValue(_EmptyRxRepo()),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorAppointmentDetailScreen(appointmentId: 'appt-d-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
          findsNothing,
        );

        // Case 4: approved + confirmed + allowSummary=true -> visible; handles SUMMARY_NOT_ALLOWED then opens preview
        final pdfRepo = _FakePdfRepository();
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('allowed_case'),
            overrides: [
              sessionProvider.overrideWith(
                () => _FakeSessionNotifier(_approvedDoctorProfile),
              ),
              appointmentRepositoryProvider.overrideWithValue(
                _FakeApptRepo(makeAppt(status: 'confirmed', allowSummary: true)),
              ),
              prescriptionRepositoryProvider.overrideWithValue(_EmptyRxRepo()),
              pdfRepositoryProvider.overrideWithValue(pdfRepo),
              pdfActionsProvider.overrideWithValue(_FakePdfActions()),
              pdfPreviewBuilderProvider.overrideWithValue(_fakePreviewBuilder),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: DoctorAppointmentDetailScreen(appointmentId: 'appt-d-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
          findsOneWidget,
        );

        pdfRepo.nextError = const ApiException(
          code: 'SUMMARY_NOT_ALLOWED',
          message: 'revoked',
          statusCode: 403,
        );
        await tester.ensureVisible(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
        );
        await tester.tap(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'The patient has not shared their health summary for this appointment.',
          ),
          findsOneWidget,
        );

        // Success opens PDF preview with Share & Print
        await tester.tap(
          find.byKey(const Key('doctor_detail_patient_summary_button')),
        );
        await tester.pumpAndSettle();
        expect(pdfRepo.doctorCalls.last.appointmentId, 'appt-d-1');
        expect(
          find.byKey(const Key('fake_pdf_preview_canvas')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pdf_preview_share_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('pdf_preview_print_button')),
          findsOneWidget,
        );
      },
    );
  });
}
