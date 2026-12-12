import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_list_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_request_screen.dart';
import 'package:sheba_bondhu/features/doctor/widgets/appointment_status_chip.dart';

class _FakeAppointmentRepository extends AppointmentRepository {
  final List<AppointmentCreatePayload> createCalls = [];
  final List<({String id, bool allowSummary})> summaryPermissionCalls = [];
  final List<({String id, String? reason})> cancelCalls = [];

  Object? createError;
  Object? listError;
  Object? detailError;
  List<AppointmentModel> appointments;
  Map<String, AppointmentModel> byId;

  _FakeAppointmentRepository({
    List<AppointmentModel>? appointments,
  })  : appointments = appointments ?? [],
        byId = {
          for (final a in appointments ?? <AppointmentModel>[]) a.id: a,
        },
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<AppointmentModel> createAppointment(
    AppointmentCreatePayload payload,
  ) async {
    createCalls.add(payload);
    if (createError != null) {
      throw createError!;
    }
    final created = AppointmentModel(
      id: 'appt-new-1',
      doctorId: payload.doctorId,
      doctorName: 'Dr. Nasrin Akter',
      specialty: 'medicine',
      specialtyName: 'Medicine',
      status: 'requested',
      preferredDate: payload.preferredDate,
      preferredTime: payload.preferredTime,
      reason: payload.reason,
      allowSummary: payload.allowSummary,
      createdAt: '2026-12-08T10:00:00+06:00',
      updatedAt: '2026-12-08T10:00:00+06:00',
    );
    appointments = [created, ...appointments];
    byId[created.id] = created;
    return created;
  }

  @override
  Future<AppointmentListResponseModel> listAppointments({
    String? status,
    int limit = 50,
    String? cursor,
  }) async {
    if (listError != null) {
      throw listError!;
    }
    return AppointmentListResponseModel(appointments: appointments);
  }

  @override
  Future<AppointmentModel> getAppointment(String appointmentId) async {
    if (detailError != null) {
      throw detailError!;
    }
    final item = byId[appointmentId];
    if (item == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Appointment not found',
        statusCode: 404,
      );
    }
    return item;
  }

  @override
  Future<AppointmentModel> updateSummaryPermission(
    String appointmentId, {
    required bool allowSummary,
  }) async {
    summaryPermissionCalls.add((id: appointmentId, allowSummary: allowSummary));
    final existing = byId[appointmentId]!;
    final updated = existing.copyWith(allowSummary: allowSummary);
    byId[appointmentId] = updated;
    return updated;
  }

  @override
  Future<AppointmentModel> cancelAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    cancelCalls.add((id: appointmentId, reason: reason));
    final existing = byId[appointmentId]!;
    final updated = existing.copyWith(
      status: 'cancelled',
      cancelledBy: 'patient',
      statusReason: reason,
    );
    byId[appointmentId] = updated;
    return updated;
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  const testDoctor = PublicDoctorModel(
    id: 'dr-1',
    name: 'Dr. Nasrin Akter',
    specialty: 'medicine',
    specialtyEn: 'Medicine',
    specialtyBn: 'মেডিসিন',
  );

  group('AppointmentRequestScreen validation, summary default, and API errors',
      () {
    testWidgets(
      'summary toggle defaults OFF, validates missing date, empty reason, >300 chars, and shows counter',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeAppointmentRepository();
        final fixedNow = DateTime(2026, 12, 8, 10, 0);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appointmentRepositoryProvider.overrideWithValue(repo),
              appointmentClockProvider.overrideWithValue(() => fixedNow),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: AppointmentRequestScreen(
                doctorId: 'dr-1',
                initialDoctor: testDoctor,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Summary toggle defaults OFF
        final summarySwitch = tester.widget<SwitchListTile>(
          find.byKey(const Key('appointment_share_summary_switch')),
        );
        expect(summarySwitch.value, isFalse);
        expect(
          find.textContaining('You can switch it off any time'),
          findsOneWidget,
        );

        // Counter starts at 0/300
        expect(find.text('0/300'), findsOneWidget);

        // Submit without date or reason -> shows inline validation errors
        await tester.ensureVisible(
          find.byKey(const Key('appointment_submit_button')),
        );
        await tester.tap(find.byKey(const Key('appointment_submit_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('appointment_date_error')), findsOneWidget);
        expect(
          find.text('Please enter the reason for your appointment.'),
          findsOneWidget,
        );
        expect(repo.createCalls, isEmpty);

        // Enter > 300 characters -> shows length error and updated counter
        final overLimitReason = 'a' * 305;
        await tester.enterText(
          find.byKey(const Key('appointment_reason_field')),
          overLimitReason,
        );
        await tester.pumpAndSettle();

        expect(find.text('305/300'), findsOneWidget);
        expect(
          find.text('Reason must be at most 300 characters.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'picks date, selects Morning chip, handles APPOINTMENT_LIMIT_REACHED and DUPLICATE_OPEN_APPOINTMENT, then submits',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeAppointmentRepository();
        final fixedNow = DateTime(2026, 12, 8, 10, 0);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appointmentRepositoryProvider.overrideWithValue(repo),
              appointmentClockProvider.overrideWithValue(() => fixedNow),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: AppointmentRequestScreen(
                doctorId: 'dr-1',
                initialDoctor: testDoctor,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pick preferred date via date picker
        await tester.tap(
          find.byKey(const Key('appointment_date_picker_field')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('10'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Select Morning chip
        await tester.tap(
          find.byKey(const Key('appointment_time_chip_morning')),
        );
        await tester.pumpAndSettle();

        // Enter valid reason
        await tester.enterText(
          find.byKey(const Key('appointment_reason_field')),
          'High blood sugar follow-up',
        );
        await tester.pumpAndSettle();
        expect(find.text('26/300'), findsOneWidget);

        // Limit error
        repo.createError = const ApiException(
          code: 'APPOINTMENT_LIMIT_REACHED',
          message: 'Limit reached',
          statusCode: 409,
        );
        await tester.ensureVisible(
          find.byKey(const Key('appointment_submit_button')),
        );
        await tester.tap(find.byKey(const Key('appointment_submit_button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('appointment_submit_error_banner')),
          findsOneWidget,
        );
        expect(
          find.textContaining('3 open appointments'),
          findsOneWidget,
        );

        // Duplicate error
        repo.createError = const ApiException(
          code: 'DUPLICATE_OPEN_APPOINTMENT',
          message: 'Duplicate',
          statusCode: 409,
        );
        await tester.tap(find.byKey(const Key('appointment_submit_button')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('already have an open appointment'),
          findsOneWidget,
        );

        // Valid submit navigates to detail screen
        repo.createError = null;
        await tester.tap(find.byKey(const Key('appointment_submit_button')));
        await tester.pumpAndSettle();

        expect(repo.createCalls.last.preferredDate, equals('2026-12-10'));
        expect(repo.createCalls.last.preferredTime, equals('morning'));
        expect(repo.createCalls.last.allowSummary, isFalse);
        expect(find.text('Appointment Details'), findsOneWidget);
      },
    );
  });

  group('AppointmentStatusChip and My Appointments', () {
    testWidgets('AppointmentStatusChip renders all 6 statuses including Expired',
        (WidgetTester tester) async {
      const expected = <String, String>{
        'requested': 'Requested',
        'confirmed': 'Confirmed',
        'completed': 'Completed',
        'cancelled': 'Cancelled',
        'rejected': 'Declined',
        'expired': 'Expired',
      };

      for (final entry in expected.entries) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: Scaffold(
              body: AppointmentStatusChip(status: entry.key),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(Key('appointment_status_chip_${entry.key}')),
          findsOneWidget,
        );
        expect(find.text(entry.value), findsOneWidget);
      }
    });

    testWidgets(
      'My Appointments segments Upcoming/Requests/Past, shows expired in Past, and handles error/retry',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeAppointmentRepository(
          appointments: const [
            AppointmentModel(
              id: 'appt-upcoming',
              doctorId: 'dr-1',
              doctorName: 'Dr. Nasrin Akter',
              specialty: 'medicine',
              status: 'confirmed',
              preferredDate: '2026-12-12',
              preferredTime: 'morning',
              scheduledAt: '2026-12-12T10:30:00+06:00',
              reason: 'Follow-up',
              allowSummary: true,
              createdAt: '2026-12-01T10:00:00+06:00',
              updatedAt: '2026-12-02T10:00:00+06:00',
            ),
            AppointmentModel(
              id: 'appt-req',
              doctorId: 'dr-2',
              doctorName: 'Dr. Tariq Hasan',
              specialty: 'cardiology',
              status: 'requested',
              preferredDate: '2026-12-15',
              preferredTime: '17:00',
              reason: 'BP check',
              allowSummary: false,
              createdAt: '2026-12-03T10:00:00+06:00',
              updatedAt: '2026-12-03T10:00:00+06:00',
            ),
            AppointmentModel(
              id: 'appt-exp',
              doctorId: 'dr-3',
              doctorName: 'Dr. Karim Mia',
              specialty: 'medicine',
              status: 'expired',
              preferredDate: '2026-12-01',
              preferredTime: 'evening',
              reason: 'Old request',
              allowSummary: false,
              createdAt: '2026-11-28T10:00:00+06:00',
              updatedAt: '2026-11-28T10:00:00+06:00',
            ),
          ],
        );

        repo.listError = const ApiException(
          code: 'NETWORK_ERROR',
          message: 'Offline',
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appointmentRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: AppointmentListScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('appointments_error')), findsOneWidget);
        repo.listError = null;
        await tester.tap(find.byKey(const Key('appointments_retry_button')));
        await tester.pumpAndSettle();

        // Upcoming segment shows confirmed appointment with 12-hour AM/PM time
        expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
        expect(find.textContaining('10:30 AM'), findsOneWidget);
        expect(find.text('Dr. Tariq Hasan'), findsNothing);

        // Requests segment shows requested appointment with 12-hour 5:00 PM
        await tester.tap(find.text('Requests'));
        await tester.pumpAndSettle();
        expect(find.text('Dr. Tariq Hasan'), findsOneWidget);
        expect(find.text('5:00 PM'), findsOneWidget);

        // Past segment shows expired appointment as Expired
        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();
        expect(find.text('Dr. Karim Mia'), findsOneWidget);
        expect(find.text('Expired'), findsOneWidget);
      },
    );

    testWidgets(
      'AppointmentDetailScreen toggles summary permission and cancels with confirmation dialog',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final repo = _FakeAppointmentRepository(
          appointments: const [
            AppointmentModel(
              id: 'appt-1',
              doctorId: 'dr-1',
              doctorName: 'Dr. Nasrin Akter',
              specialty: 'medicine',
              status: 'confirmed',
              preferredDate: '2026-12-12',
              preferredTime: 'morning',
              scheduledAt: '2026-12-12T14:15:00+06:00',
              reason: 'Routine check',
              allowSummary: false,
              createdAt: '2026-12-01T10:00:00+06:00',
              updatedAt: '2026-12-02T10:00:00+06:00',
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appointmentRepositoryProvider.overrideWithValue(repo),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: AppointmentDetailScreen(appointmentId: 'appt-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Scheduled time box shows 12-hour AM/PM time
        expect(
          find.byKey(const Key('appointment_detail_scheduled_time_box')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('appointment_detail_scheduled_time_box')),
            matching: find.textContaining('2:15 PM'),
          ),
          findsOneWidget,
        );

        // Toggle summary sharing
        await tester.ensureVisible(
          find.byKey(const Key('appointment_detail_summary_switch')),
        );
        await tester.tap(
          find.byKey(const Key('appointment_detail_summary_switch')),
        );
        await tester.pumpAndSettle();

        expect(repo.summaryPermissionCalls.length, equals(1));
        expect(repo.summaryPermissionCalls.first.allowSummary, isTrue);

        // Cancel flow with confirmation dialog
        await tester.ensureVisible(
          find.byKey(const Key('appointment_detail_cancel_button')),
        );
        await tester.tap(
          find.byKey(const Key('appointment_detail_cancel_button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cancel this appointment?'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('appointment_cancel_reason_field')),
          'Travelling',
        );
        await tester.tap(
          find.byKey(const Key('appointment_cancel_dialog_confirm')),
        );
        await tester.pumpAndSettle();

        expect(repo.cancelCalls.length, equals(1));
        expect(repo.cancelCalls.first.reason, equals('Travelling'));
        expect(find.text('Cancelled by you'), findsOneWidget);
      },
    );

    testWidgets(
      'My Appointments debugPrints DioException details and shows error code in debug builds',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final logs = <String>[];
        final originalDebugPrint = debugPrint;
        debugPrint = (String? message, {int? wrapWidth}) {
          if (message != null) {
            logs.add(message);
          }
        };

        try {
          final dioError = DioException(
            requestOptions: RequestOptions(path: '/appointments'),
            response: Response(
              requestOptions: RequestOptions(path: '/appointments'),
              statusCode: 500,
              data: <String, dynamic>{
                'error': <String, dynamic>{
                  'code': 'INTERNAL_ERROR',
                  'message': 'An unexpected error occurred',
                },
              },
            ),
            type: DioExceptionType.badResponse,
          );

          final repo = _FakeAppointmentRepository()..listError = dioError;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                appointmentRepositoryProvider.overrideWithValue(repo),
              ],
              child: const MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                locale: Locale('en'),
                home: AppointmentListScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('appointments_error')), findsOneWidget);
          expect(find.textContaining('INTERNAL_ERROR'), findsOneWidget);
          expect(
            logs.any(
              (line) =>
                  line.contains('500') &&
                  line.contains('INTERNAL_ERROR') &&
                  line.contains('An unexpected error occurred'),
            ),
            isTrue,
          );
        } finally {
          debugPrint = originalDebugPrint;
        }
      },
    );
  });
}
