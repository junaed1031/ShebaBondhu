import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_dashboard_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_list_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/write_prescription_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/confirm_appointment_dialog.dart';

class _FakeDoctorUser extends Fake implements User {
  @override
  String get uid => 'doc-1';
  @override
  String? get email => 'doc@test.com';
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
      SessionState.authenticated(_FakeDoctorUser(), profile);
}

class _FakeAppointmentRepository extends AppointmentRepository {
  List<AppointmentModel> items;
  ApiException? nextError;
  String? lastConfirmedId;
  String? lastConfirmedScheduledAt;
  String? lastRejectedId;
  String? lastRejectedReason;
  String? lastCompletedId;
  String? lastCancelledId;
  String? lastCancelledReason;

  _FakeAppointmentRepository({List<AppointmentModel>? initial})
      : items = List<AppointmentModel>.from(initial ?? const []),
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<AppointmentListResponseModel> listAppointments({
    String? status,
    int limit = 50,
    String? cursor,
  }) async {
    return AppointmentListResponseModel(appointments: items);
  }

  @override
  Future<AppointmentModel> getAppointment(String appointmentId) async {
    return items.firstWhere((a) => a.id == appointmentId);
  }

  @override
  Future<AppointmentModel> confirmAppointment(
    String appointmentId, {
    String? scheduledAt,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastConfirmedId = appointmentId;
    lastConfirmedScheduledAt = scheduledAt;
    final idx = items.indexWhere((a) => a.id == appointmentId);
    final updated = items[idx].copyWith(
      status: 'confirmed',
      scheduledAt: scheduledAt ?? '2026-12-10T09:00:00+06:00',
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<AppointmentModel> rejectAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastRejectedId = appointmentId;
    lastRejectedReason = reason;
    final idx = items.indexWhere((a) => a.id == appointmentId);
    final updated = items[idx].copyWith(
      status: 'rejected',
      statusReason: reason,
    );
    items[idx] = updated;
    return updated;
  }

  @override
  Future<AppointmentModel> completeAppointment(String appointmentId) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastCompletedId = appointmentId;
    final idx = items.indexWhere((a) => a.id == appointmentId);
    final updated = items[idx].copyWith(status: 'completed');
    items[idx] = updated;
    return updated;
  }

  @override
  Future<AppointmentModel> cancelAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastCancelledId = appointmentId;
    lastCancelledReason = reason;
    final idx = items.indexWhere((a) => a.id == appointmentId);
    final updated = items[idx].copyWith(
      status: 'cancelled',
      cancelledBy: 'doctor',
      statusReason: reason,
    );
    items[idx] = updated;
    return updated;
  }
}

class _FakePrescriptionRepository extends PrescriptionRepository {
  List<PrescriptionModel> prescriptions;
  String? lastCreatedAppointmentId;
  PrescriptionCreatePayload? lastPayload;

  _FakePrescriptionRepository({List<PrescriptionModel>? initial})
      : prescriptions = List<PrescriptionModel>.from(initial ?? const []),
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<PrescriptionListResponseModel> listPrescriptions({
    String? status,
    int limit = 20,
    String? cursor,
  }) async {
    return PrescriptionListResponseModel(prescriptions: prescriptions);
  }

  @override
  Future<PrescriptionModel> createPrescription(
    String appointmentId,
    PrescriptionCreatePayload payload,
  ) async {
    lastCreatedAppointmentId = appointmentId;
    lastPayload = payload;
    final created = PrescriptionModel(
      id: 'rx-created-1',
      appointmentId: appointmentId,
      patientId: 'p-1',
      doctorId: 'doc-1',
      doctorName: 'Dr. Karim',
      patientName: 'Rahela Begum',
      appointmentDate: '2026-12-10',
      items: [
        for (var i = 0; i < payload.items.length; i++)
          PrescriptionItemModel(
            id: 'item-${i + 1}',
            medicineName: payload.items[i].medicineName,
            doseText: payload.items[i].doseText,
            times: payload.items[i].times ?? payload.items[i].frequencyNote,
            frequencyNote: payload.items[i].frequencyNote,
            instructions: payload.items[i].instructions,
            durationDays: payload.items[i].durationDays,
          ),
      ],
      doctorNote: payload.doctorNote,
      status: 'sent',
      createdAt: '2026-12-08T19:00:00+06:00',
      updatedAt: '2026-12-08T19:00:00+06:00',
    );
    prescriptions.insert(0, created);
    return created;
  }
}

const _approvedDoctor = UserModel(
  uid: 'doc-1',
  name: 'Dr. Karim',
  role: 'doctor',
  language: 'en',
  consentGiven: true,
  specialty: 'medicine',
  bmdcNumber: 'A-12345',
  verificationStatus: 'approved',
);

const _pendingDoctor = UserModel(
  uid: 'doc-2',
  name: 'Dr. Pending',
  role: 'doctor',
  language: 'en',
  consentGiven: true,
  specialty: 'medicine',
  bmdcNumber: 'A-99999',
  verificationStatus: 'pending',
);

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('DoctorAppointmentHelpers Unit Tests', () {
    test('validatePrescriptionDrafts rejects > 10 items and empty fields', () {
      final elevenDrafts = List.generate(
        11,
        (i) => PrescriptionItemDraft(
          medicineName: 'Med $i',
          times: const ['08:00'],
        ),
      );
      final tooMany = validatePrescriptionDrafts(elevenDrafts);
      expect(tooMany.isValid, isFalse);
      expect(tooMany.formErrors, contains(PrescriptionFormError.tooManyItems));

      final badRow = validatePrescriptionDrafts([
        PrescriptionItemDraft(
          medicineName: '',
          useExactTimes: false,
          frequencyNote: '',
          durationDaysText: '400',
        ),
      ]);
      expect(badRow.isValid, isFalse);
      expect(
        badRow.itemErrors[0],
        containsAll([
          PrescriptionItemError.missingMedicineName,
          PrescriptionItemError.missingSchedule,
          PrescriptionItemError.invalidDurationDays,
        ]),
      );

      final valid = validatePrescriptionDrafts([
        PrescriptionItemDraft(
          medicineName: 'Amlodipine',
          doseText: '5mg',
          useExactTimes: true,
          times: const ['08:00'],
          durationDaysText: '30',
        ),
      ]);
      expect(valid.isValid, isTrue);
    });
  });

  group('ConfirmAppointmentDialog Time Validation Tests', () {
    testWidgets(
        'defaults to preferred date/time in 12-hour format and rejects past times',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final pastPreferredAppt = const AppointmentModel(
        id: 'appt-past-time',
        doctorId: 'doc-1',
        doctorName: 'Dr. Karim',
        patientId: 'p-1',
        patientName: 'Rahela Begum',
        status: 'requested',
        preferredDate: '2026-12-08',
        preferredTime: 'morning', // defaults to 09:00
        reason: 'Follow up',
        allowSummary: false,
        createdAt: '2026-12-08T08:00:00+06:00',
        updatedAt: '2026-12-08T08:00:00+06:00',
      );

      String? returnedIso;
      // Now is 19:20 on 2026-12-08, so default 2026-12-08 09:00 is in the past.
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  returnedIso = await showDialog<String?>(
                    context: ctx,
                    builder: (_) => ConfirmAppointmentDialog(
                      appointment: pastPreferredAppt,
                      nowProvider: () => DateTime(2026, 12, 8, 19, 20),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('9:00 AM'), findsOneWidget);
      expect(
        find.byKey(const Key('confirm_appointment_past_time_error')),
        findsOneWidget,
      );

      // Tapping Confirm with past time blocks pop
      await tester.tap(find.byKey(const Key('confirm_appointment_submit_button')));
      await tester.pumpAndSettle();
      expect(returnedIso, isNull);
      expect(find.byKey(const Key('confirm_appointment_submit_button')), findsOneWidget);
    });

    testWidgets('accepts future preferred date/time and returns Dhaka ISO string',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final futureAppt = const AppointmentModel(
        id: 'appt-future',
        doctorId: 'doc-1',
        doctorName: 'Dr. Karim',
        patientId: 'p-1',
        patientName: 'Rahela Begum',
        status: 'requested',
        preferredDate: '2026-12-10',
        preferredTime: '15:30',
        reason: 'Sugar check',
        allowSummary: true,
        createdAt: '2026-12-08T10:00:00+06:00',
        updatedAt: '2026-12-08T10:00:00+06:00',
      );

      String? returnedIso;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  returnedIso = await showDialog<String?>(
                    context: ctx,
                    builder: (_) => ConfirmAppointmentDialog(
                      appointment: futureAppt,
                      nowProvider: () => DateTime(2026, 12, 8, 19, 20),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('3:30 PM'), findsOneWidget);
      expect(
        find.byKey(const Key('confirm_appointment_past_time_error')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('confirm_appointment_submit_button')));
      await tester.pumpAndSettle();
      expect(returnedIso, equals('2026-12-10T15:30:00+06:00'));
    });
  });

  group('Doctor Home Dashboard & Request Card Actions Tests', () {
    testWidgets(
        'unapproved doctor sees status banner and no appointment tabs or actions',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final apptRepo = _FakeAppointmentRepository(initial: [
        const AppointmentModel(
          id: 'appt-1',
          doctorId: 'doc-2',
          doctorName: 'Dr. Pending',
          patientId: 'p-1',
          patientName: 'Rahela Begum',
          patientAge: 62,
          patientGender: 'female',
          status: 'requested',
          preferredDate: '2026-12-10',
          preferredTime: 'morning',
          reason: 'High sugar',
          allowSummary: true,
          createdAt: '2026-12-08T10:00:00+06:00',
          updatedAt: '2026-12-08T10:00:00+06:00',
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appointmentRepositoryProvider.overrideWithValue(apptRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: DoctorDashboardBody(
                profile: _pendingDoctor,
                welcomeText: 'Hello, Dr. Pending',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('doctor_status_banner_pending')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('doctor_appointments_tabs')), findsNothing);
      expect(find.byKey(const Key('request_card_confirm_appt-1')), findsNothing);
      expect(find.byKey(const Key('request_card_reject_appt-1')), findsNothing);
    });

    testWidgets(
        'request card displays demographics, reason, preferred time, summary sharing, and handles confirm/reject + errors',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final apptRepo = _FakeAppointmentRepository(initial: [
        const AppointmentModel(
          id: 'appt-1',
          doctorId: 'doc-1',
          doctorName: 'Dr. Karim',
          patientId: 'p-1',
          patientName: 'Rahela Begum',
          patientAge: 62,
          patientGender: 'female',
          status: 'requested',
          preferredDate: '2026-12-10',
          preferredTime: 'morning',
          reason: 'Persistent high sugar',
          allowSummary: true,
          createdAt: '2026-12-08T10:00:00+06:00',
          updatedAt: '2026-12-08T10:00:00+06:00',
        ),
        const AppointmentModel(
          id: 'appt-2',
          doctorId: 'doc-1',
          doctorName: 'Dr. Karim',
          patientId: 'p-2',
          patientName: 'Kamal Hasan',
          patientAge: 55,
          patientGender: 'male',
          status: 'requested',
          preferredDate: '2026-12-11',
          preferredTime: 'evening',
          reason: 'BP checkup',
          allowSummary: false,
          createdAt: '2026-12-08T11:00:00+06:00',
          updatedAt: '2026-12-08T11:00:00+06:00',
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appointmentRepositoryProvider.overrideWithValue(apptRepo),
            appointmentClockProvider.overrideWithValue(
              () => DateTime(2026, 12, 8, 19, 20),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: DoctorDashboardBody(
                profile: _approvedDoctor,
                welcomeText: 'Hello, Dr. Karim',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tabs: Requests, Upcoming, Past
      expect(find.byKey(const Key('doctor_tab_requests')), findsOneWidget);
      expect(find.byKey(const Key('doctor_tab_upcoming')), findsOneWidget);
      expect(find.byKey(const Key('doctor_tab_past')), findsOneWidget);

      // Request card fields
      expect(find.text('Rahela Begum'), findsOneWidget);
      expect(find.text('62 yrs • Female'), findsOneWidget);
      expect(find.text('Persistent high sugar'), findsOneWidget);
      expect(find.text('Health summary shared'), findsOneWidget);

      expect(find.text('Kamal Hasan'), findsOneWidget);
      expect(find.text('55 yrs • Male'), findsOneWidget);
      expect(find.text('Health summary not shared'), findsOneWidget);

      // Error handling: INVALID_TRANSITION
      apptRepo.nextError = const ApiException(
        code: 'INVALID_TRANSITION',
        message: 'Cannot confirm appointment',
        statusCode: 409,
      );
      await tester.tap(find.byKey(const Key('request_card_confirm_appt-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_appointment_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This appointment status has already changed. Please refresh and try again.',
        ),
        findsOneWidget,
      );

      // Error handling: FORBIDDEN (not approved)
      apptRepo.nextError = const ApiException(
        code: 'FORBIDDEN',
        message: 'Only approved active doctors can confirm appointments',
        statusCode: 403,
      );
      await tester.tap(find.byKey(const Key('request_card_confirm_appt-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_appointment_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Your doctor account is not approved for this action yet.'),
        findsOneWidget,
      );

      // Happy path confirm appt-1 -> moves to Upcoming
      await tester.tap(find.byKey(const Key('request_card_confirm_appt-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_appointment_submit_button')));
      await tester.pumpAndSettle();
      expect(apptRepo.lastConfirmedId, 'appt-1');
      expect(apptRepo.lastConfirmedScheduledAt, '2026-12-10T09:00:00+06:00');
      expect(find.text('Rahela Begum'), findsNothing);

      // Reject appt-2 with optional reason -> moves to Past
      await tester.tap(find.byKey(const Key('request_card_reject_appt-2')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reject_appointment_reason_field')),
        'Out of town',
      );
      await tester.tap(find.byKey(const Key('reject_appointment_confirm_button')));
      await tester.pumpAndSettle();
      expect(apptRepo.lastRejectedId, 'appt-2');
      expect(apptRepo.lastRejectedReason, 'Out of town');

      // Switch to Upcoming tab -> sees appt-1
      await tester.tap(find.byKey(const Key('doctor_tab_upcoming')));
      await tester.pumpAndSettle();
      expect(find.text('Rahela Begum'), findsOneWidget);

      // Switch to Past tab -> sees appt-2
      await tester.tap(find.byKey(const Key('doctor_tab_past')));
      await tester.pumpAndSettle();
      expect(find.text('Kamal Hasan'), findsOneWidget);
    });
  });

  group('Doctor Appointment Detail Tests', () {
    testWidgets(
        'Mark completed is disabled before scheduled time and enabled after, Cancel and Write prescription work',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final appt = const AppointmentModel(
        id: 'appt-conf-1',
        doctorId: 'doc-1',
        doctorName: 'Dr. Karim',
        patientId: 'p-1',
        patientName: 'Rahela Begum',
        patientAge: 62,
        patientGender: 'female',
        status: 'confirmed',
        preferredDate: '2026-12-10',
        preferredTime: 'morning',
        scheduledAt: '2026-12-10T09:00:00+06:00',
        reason: 'Sugar control',
        allowSummary: false,
        createdAt: '2026-12-08T10:00:00+06:00',
        updatedAt: '2026-12-08T11:00:00+06:00',
      );
      final apptRepo = _FakeAppointmentRepository(initial: [appt]);
      final rxRepo = _FakePrescriptionRepository();

      // Case 1: before scheduled time (2026-12-10 08:30)
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider
                .overrideWith(() => _FakeSessionNotifier(_approvedDoctor)),
            appointmentRepositoryProvider.overrideWithValue(apptRepo),
            prescriptionRepositoryProvider.overrideWithValue(rxRepo),
            appointmentClockProvider
                .overrideWithValue(() => DateTime(2026, 12, 10, 8, 30)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: DoctorAppointmentDetailScreen(appointmentId: 'appt-conf-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final disabledCompleteBtn = tester.widget<FilledButton>(
        find.byKey(const Key('doctor_detail_complete_button')),
      );
      expect(disabledCompleteBtn.onPressed, isNull);
      expect(
        find.byKey(const Key('doctor_detail_complete_early_hint')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('doctor_detail_write_prescription_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('doctor_detail_cancel_button')),
        findsOneWidget,
      );

      // Case 2: after scheduled time (2026-12-10 09:30)
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider
                .overrideWith(() => _FakeSessionNotifier(_approvedDoctor)),
            appointmentRepositoryProvider.overrideWithValue(apptRepo),
            prescriptionRepositoryProvider.overrideWithValue(rxRepo),
            appointmentClockProvider
                .overrideWithValue(() => DateTime(2026, 12, 10, 9, 30)),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: DoctorAppointmentDetailScreen(appointmentId: 'appt-conf-1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final enabledCompleteBtn = tester.widget<FilledButton>(
        find.byKey(const Key('doctor_detail_complete_button')),
      );
      expect(enabledCompleteBtn.onPressed, isNotNull);

      await tester.ensureVisible(
        find.byKey(const Key('doctor_detail_complete_button')),
      );
      await tester.tap(find.byKey(const Key('doctor_detail_complete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('doctor_complete_dialog_confirm')));
      await tester.pumpAndSettle();

      expect(apptRepo.lastCompletedId, 'appt-conf-1');
    });
  });

  group('Prescription Form, Max 10 Rows, Summary & Sent List Tests', () {
    testWidgets(
        'enforces max 10 rows, validates fields, shows summary before sending, and never shows interaction advice',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final rxRepo = _FakePrescriptionRepository();
      const appt = AppointmentModel(
        id: 'appt-conf-1',
        doctorId: 'doc-1',
        doctorName: 'Dr. Karim',
        patientId: 'p-1',
        patientName: 'Rahela Begum',
        status: 'confirmed',
        preferredDate: '2026-12-10',
        reason: 'Sugar control',
        allowSummary: false,
        createdAt: '2026-12-08T10:00:00+06:00',
        updatedAt: '2026-12-08T11:00:00+06:00',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prescriptionRepositoryProvider.overrideWithValue(rxRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: WritePrescriptionScreen(
              appointmentId: 'appt-conf-1',
              initialAppointment: appt,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Add 9 more rows to reach 10
      for (var i = 1; i < 10; i++) {
        await tester.ensureVisible(
          find.byKey(const Key('prescription_add_item_button')),
        );
        await tester.tap(find.byKey(const Key('prescription_add_item_button')));
        await tester.pumpAndSettle();
      }

      expect(find.byKey(const Key('prescription_item_row_9')), findsOneWidget);
      expect(find.byKey(const Key('prescription_item_row_10')), findsNothing);
      final addBtn = tester.widget<OutlinedButton>(
        find.byKey(const Key('prescription_add_item_button')),
      );
      expect(addBtn.onPressed, isNull);
      expect(
        find.byKey(const Key('prescription_max_items_notice')),
        findsOneWidget,
      );

      // Remove rows back down to 1
      for (var i = 9; i >= 1; i--) {
        await tester.ensureVisible(
          find.byKey(Key('prescription_remove_item_$i')),
        );
        await tester.tap(find.byKey(Key('prescription_remove_item_$i')));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('prescription_item_row_1')), findsNothing);

      // Empty medicine name blocks review
      await tester.ensureVisible(
        find.byKey(const Key('prescription_review_button')),
      );
      await tester.tap(find.byKey(const Key('prescription_review_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a medicine name.'), findsWidgets);
      expect(find.byKey(const Key('prescription_summary_view')), findsNothing);

      // Enter valid medicine item
      await tester.ensureVisible(
        find.byKey(const Key('prescription_med_name_0')),
      );
      await tester.enterText(
        find.byKey(const Key('prescription_med_name_0')),
        'Amlodipine',
      );
      await tester.enterText(
        find.byKey(const Key('prescription_dose_0')),
        '5mg',
      );
      await tester.enterText(
        find.byKey(const Key('prescription_instructions_0')),
        'After breakfast',
      );
      await tester.enterText(
        find.byKey(const Key('prescription_duration_0')),
        '30',
      );
      await tester.enterText(
        find.byKey(const Key('prescription_doctor_note_field')),
        'Monitor BP daily',
      );

      await tester.ensureVisible(
        find.byKey(const Key('prescription_review_button')),
      );
      await tester.tap(find.byKey(const Key('prescription_review_button')));
      await tester.pumpAndSettle();

      // Summary screen shown before sending
      expect(find.byKey(const Key('prescription_summary_view')), findsOneWidget);
      expect(find.text('For Rahela Begum'), findsOneWidget);
      expect(find.text('Amlodipine (5mg)'), findsOneWidget);
      expect(find.text('Monitor BP daily'), findsOneWidget);

      // Never show interaction advice or medical recommendations
      expect(find.textContaining('interaction'), findsNothing);
      expect(find.textContaining('No warning does not mean'), findsNothing);

      // Send prescription
      await tester.tap(
        find.byKey(const Key('prescription_summary_send_button')),
      );
      await tester.pumpAndSettle();

      expect(rxRepo.lastCreatedAppointmentId, 'appt-conf-1');
      expect(rxRepo.lastPayload?.items.length, 1);
      expect(rxRepo.lastPayload?.items.first.medicineName, 'Amlodipine');
      expect(rxRepo.lastPayload?.items.first.doseText, '5mg');
      expect(rxRepo.lastPayload?.items.first.durationDays, 30);
      expect(rxRepo.lastPayload?.doctorNote, 'Monitor BP daily');
    });

    testWidgets(
        'sent prescription list displays sent, confirmed, and declined statuses',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final rxRepo = _FakePrescriptionRepository(initial: const [
        PrescriptionModel(
          id: 'rx-1',
          appointmentId: 'a-1',
          patientId: 'p-1',
          doctorId: 'doc-1',
          doctorName: 'Dr. Karim',
          patientName: 'Rahela Begum',
          appointmentDate: '2026-12-10',
          items: [
            PrescriptionItemModel(
              id: 'i-1',
              medicineName: 'Amlodipine',
              times: ['08:00'],
            ),
          ],
          status: 'sent',
          createdAt: '2026-12-08T10:00:00+06:00',
          updatedAt: '2026-12-08T10:00:00+06:00',
        ),
        PrescriptionModel(
          id: 'rx-2',
          appointmentId: 'a-2',
          patientId: 'p-2',
          doctorId: 'doc-1',
          doctorName: 'Dr. Karim',
          patientName: 'Kamal Hasan',
          appointmentDate: '2026-12-09',
          items: [
            PrescriptionItemModel(
              id: 'i-2',
              medicineName: 'Metformin',
              times: ['08:00', '20:00'],
            ),
          ],
          status: 'confirmed',
          createdAt: '2026-12-08T09:00:00+06:00',
          updatedAt: '2026-12-08T09:30:00+06:00',
        ),
        PrescriptionModel(
          id: 'rx-3',
          appointmentId: 'a-3',
          patientId: 'p-3',
          doctorId: 'doc-1',
          doctorName: 'Dr. Karim',
          patientName: 'Salma Akter',
          appointmentDate: '2026-12-08',
          items: [
            PrescriptionItemModel(
              id: 'i-3',
              medicineName: 'Napa',
              times: ['08:00'],
            ),
          ],
          status: 'declined',
          createdAt: '2026-12-08T08:00:00+06:00',
          updatedAt: '2026-12-08T08:30:00+06:00',
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prescriptionRepositoryProvider.overrideWithValue(rxRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: DoctorPrescriptionListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('prescription_status_chip_sent')), findsOneWidget);
      expect(
        find.byKey(const Key('prescription_status_chip_confirmed')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('prescription_status_chip_declined')),
        findsOneWidget,
      );
    });
  });
}
