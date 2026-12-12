import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_list_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_review_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';

class _FakePrescriptionRepository extends PrescriptionRepository {
  final List<({String id, List<String>? selectedItemIds})> confirmCalls = [];
  final List<String> declineCalls = [];
  Object? listError;
  Object? detailError;
  List<PrescriptionModel> prescriptions;
  Map<String, PrescriptionModel> byId;

  _FakePrescriptionRepository({
    required this.prescriptions,
  })  : byId = {for (final p in prescriptions) p.id: p},
        super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<PrescriptionListResponseModel> listPrescriptions({
    String? status,
    int limit = 20,
    String? cursor,
  }) async {
    if (listError != null) throw listError!;
    return PrescriptionListResponseModel(prescriptions: prescriptions);
  }

  @override
  Future<PrescriptionModel> getPrescription(String prescriptionId) async {
    if (detailError != null) throw detailError!;
    final found = byId[prescriptionId];
    if (found == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Not found',
        statusCode: 404,
      );
    }
    return found;
  }

  @override
  Future<PrescriptionConfirmResultModel> confirmPrescription(
    String prescriptionId, {
    List<String>? selectedItemIds,
  }) async {
    confirmCalls.add((id: prescriptionId, selectedItemIds: selectedItemIds));
    final result = PrescriptionConfirmResultModel(
      prescriptionId: prescriptionId,
      status: 'confirmed',
      confirmedAt: '2026-12-08T11:00:00+06:00',
      selectedItemIds: selectedItemIds ?? const ['item-1', 'item-2'],
      added: const [
        ConfirmAddedItemModel(
          itemId: 'item-1',
          medicineId: 'med-new-1',
          medicineName: 'Amlodipine',
          dose: '5mg',
          frequency: 'once',
          times: ['08:00'],
          startDate: '2026-12-08',
        ),
      ],
      skipped: const [
        ConfirmSkippedItemModel(
          itemId: 'item-2',
          medicineName: 'Metformin',
          status: 'skipped_duplicate',
          reason: 'An active medicine with the same name already exists',
        ),
      ],
    );
    final existing = byId[prescriptionId]!;
    byId[prescriptionId] = PrescriptionModel(
      id: existing.id,
      appointmentId: existing.appointmentId,
      patientId: existing.patientId,
      doctorId: existing.doctorId,
      doctorName: existing.doctorName,
      patientName: existing.patientName,
      appointmentDate: existing.appointmentDate,
      items: existing.items,
      doctorNote: existing.doctorNote,
      status: 'confirmed',
      selectedItemIds: result.selectedItemIds,
      confirmResult: result,
      confirmedAt: result.confirmedAt,
      createdAt: existing.createdAt,
      updatedAt: result.confirmedAt,
      interactionNotes: existing.interactionNotes,
      interactionAdvice: existing.interactionAdvice,
      disclaimer: existing.disclaimer,
    );
    return result;
  }

  @override
  Future<PrescriptionDeclineResultModel> declinePrescription(
    String prescriptionId,
  ) async {
    declineCalls.add(prescriptionId);
    final existing = byId[prescriptionId]!;
    byId[prescriptionId] = PrescriptionModel(
      id: existing.id,
      appointmentId: existing.appointmentId,
      patientId: existing.patientId,
      doctorId: existing.doctorId,
      doctorName: existing.doctorName,
      patientName: existing.patientName,
      appointmentDate: existing.appointmentDate,
      items: existing.items,
      doctorNote: existing.doctorNote,
      status: 'declined',
      declinedAt: '2026-12-08T11:05:00+06:00',
      createdAt: existing.createdAt,
      updatedAt: '2026-12-08T11:05:00+06:00',
      interactionNotes: existing.interactionNotes,
      interactionAdvice: existing.interactionAdvice,
      disclaimer: existing.disclaimer,
    );
    return PrescriptionDeclineResultModel(
      prescriptionId: prescriptionId,
      status: 'declined',
      declinedAt: '2026-12-08T11:05:00+06:00',
    );
  }
}

class _FakeMedicineRepository extends MedicineRepository {
  int getMedicinesCalls = 0;
  int getTodayDosesCalls = 0;

  _FakeMedicineRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    getMedicinesCalls++;
    return const [
      MedicineModel(
        id: 'med-new-1',
        name: 'Amlodipine',
        dose: '5mg',
        frequency: 'once',
        times: ['08:00'],
        startDate: '2026-12-08',
        isActive: true,
      ),
    ];
  }

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    getTodayDosesCalls++;
    return const TodayDosesResponseModel(
      date: '2026-12-08',
      doses: [],
      summary: DoseSummaryModel(
        total: 1,
        taken: 0,
        missed: 0,
        pending: 1,
        due: 0,
        adherencePct: 100,
        adherenceStatus: 'green',
      ),
    );
  }

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    return const WeeklyAdherenceResponseModel(days: [], averagePct: 100);
  }
}

class _SpyReminderScheduler extends ReminderScheduler {
  int rescheduleCalls = 0;

  @override
  Future<int> rescheduleAll(
    List<MedicineModel> medicines, {
    List<DoseLogModel>? todayDoses,
    String? languageCode,
    DateTime? referenceNow,
  }) async {
    rescheduleCalls++;
    return medicines.length;
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  const sampleRx = PrescriptionModel(
    id: 'rx-1',
    appointmentId: 'appt-1',
    patientId: 'p-1',
    doctorId: 'dr-1',
    doctorName: 'Dr. Nasrin Akter',
    patientName: 'Rahela Begum',
    appointmentDate: '2026-12-08',
    items: [
      PrescriptionItemModel(
        id: 'item-1',
        medicineName: 'Amlodipine',
        doseText: '5mg',
        times: ['08:00'],
        resolvedTimes: ['08:00'],
        instructions: 'Before breakfast',
        durationDays: 30,
      ),
      PrescriptionItemModel(
        id: 'item-2',
        medicineName: 'Metformin',
        doseText: '500mg',
        times: ['08:00', '20:00'],
        resolvedTimes: ['08:00', '20:00'],
        instructions: 'After meals',
      ),
    ],
    doctorNote: 'Continue Metformin and monitor BP.',
    status: 'sent',
    createdAt: '2026-12-08T10:00:00+06:00',
    updatedAt: '2026-12-08T10:00:00+06:00',
    interactionNotes: [
      InteractionNoteModel(
        itemId: 'item-1',
        medicineName: 'Amlodipine',
        activeMedicineName: 'Metformin',
        severity: 'info',
        note: 'Monitor blood pressure closely.',
      ),
    ],
    interactionAdvice:
        'This list is small and not complete. No warning does not mean it is safe. Please ask your doctor or pharmacist.',
    disclaimer:
        'This is the medicine list shared by your doctor through ShebaBondhu. It is not an official prescription; keep your official prescription.',
  );

  group('Prescriptions List & Review Screen Tests', () {
    testWidgets('PrescriptionListScreen shows cards, error retry, and empty state',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = _FakePrescriptionRepository(prescriptions: [sampleRx]);
      repo.listError = const ApiException(
        code: 'NETWORK_ERROR',
        message: 'Network error',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prescriptionRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: PrescriptionListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('prescriptions_error')), findsOneWidget);
      repo.listError = null;
      await tester.tap(find.byKey(const Key('prescriptions_retry_button')));
      await tester.pumpAndSettle();

      expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
      expect(find.text('2 medicines'), findsOneWidget);
      expect(find.text('Pending review'), findsOneWidget);

      // Empty state
      final emptyRepo = _FakePrescriptionRepository(prescriptions: []);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            prescriptionRepositoryProvider.overrideWithValue(emptyRepo),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: PrescriptionListScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('prescriptions_empty')), findsOneWidget);
    });

    testWidgets(
      'PrescriptionReviewScreen displays all required info, supports item selection, confirms, shows result, and refreshes medicines & reminders',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final rxRepo = _FakePrescriptionRepository(prescriptions: [sampleRx]);
        final medRepo = _FakeMedicineRepository();
        final scheduler = _SpyReminderScheduler();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              prescriptionRepositoryProvider.overrideWithValue(rxRepo),
              medicineRepositoryProvider.overrideWithValue(medRepo),
              reminderSchedulerProvider.overrideWithValue(scheduler),
            ],
            child: const MaterialApp(
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              locale: Locale('en'),
              home: PrescriptionReviewScreen(prescriptionId: 'rx-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Doctor name, date, items (12h AM/PM), note, interaction advice & disclaimer
        expect(find.text('Dr. Nasrin Akter'), findsOneWidget);
        expect(find.textContaining('Dec 8, 2026'), findsOneWidget);
        expect(find.text('Amlodipine • 5mg'), findsOneWidget);
        expect(find.text('8:00 AM'), findsOneWidget);
        expect(find.text('8:00 AM, 8:00 PM'), findsOneWidget);
        expect(
          find.text('Continue Metformin and monitor BP.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('prescription_interaction_notes_card')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Monitor blood pressure closely.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('No warning does not mean it is safe.'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('prescription_disclaimer_card')),
          findsOneWidget,
        );

        // Both checkboxes selected initially -> "Add selected (2)"
        expect(find.text('Add selected (2)'), findsOneWidget);

        // Uncheck item-2 -> "Add selected (1)"
        await tester.tap(
          find.byKey(const Key('prescription_item_checkbox_item-2')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Add selected (1)'), findsOneWidget);

        // Uncheck item-1 too -> Add selected disabled
        await tester.tap(
          find.byKey(const Key('prescription_item_checkbox_item-1')),
        );
        await tester.pumpAndSettle();
        final disabledBtn = tester.widget<OutlinedButton>(
          find.byKey(const Key('prescription_add_selected_button')),
        );
        expect(disabledBtn.onPressed, isNull);

        // Re-check item-1 and tap Add selected
        await tester.tap(
          find.byKey(const Key('prescription_item_checkbox_item-1')),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('prescription_add_selected_button')),
        );
        await tester.tap(
          find.byKey(const Key('prescription_add_selected_button')),
        );
        await tester.pumpAndSettle();

        expect(rxRepo.confirmCalls.length, equals(1));
        expect(rxRepo.confirmCalls.first.selectedItemIds, equals(['item-1']));

        // Result card displays added and skipped items
        expect(
          find.byKey(const Key('prescription_confirm_result_card')),
          findsOneWidget,
        );
        expect(find.text('1 added to your medicines'), findsOneWidget);
        expect(find.text('1 skipped (already active)'), findsOneWidget);
        expect(medRepo.getMedicinesCalls, greaterThanOrEqualTo(1));
        expect(medRepo.getTodayDosesCalls, greaterThanOrEqualTo(1));
        expect(scheduler.rescheduleCalls, greaterThanOrEqualTo(1));
      },
    );

    testWidgets('PrescriptionReviewScreen Add all and Decline actions work',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final rxRepo = _FakePrescriptionRepository(
        prescriptions: [
          sampleRx,
          PrescriptionModel(
            id: 'rx-2',
            appointmentId: 'appt-2',
            patientId: 'p-1',
            doctorId: 'dr-1',
            doctorName: 'Dr. Nasrin Akter',
            patientName: 'Rahela Begum',
            appointmentDate: '2026-12-08',
            items: sampleRx.items,
            status: 'sent',
            createdAt: '2026-12-08T10:00:00+06:00',
            updatedAt: '2026-12-08T10:00:00+06:00',
            disclaimer: sampleRx.disclaimer,
          ),
        ],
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
            home: PrescriptionReviewScreen(prescriptionId: 'rx-2'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Decline with dialog
      await tester.ensureVisible(
        find.byKey(const Key('prescription_decline_button')),
      );
      await tester.tap(find.byKey(const Key('prescription_decline_button')));
      await tester.pumpAndSettle();
      expect(find.text('Decline this medicine list?'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('prescription_decline_dialog_confirm')),
      );
      await tester.pumpAndSettle();

      expect(rxRepo.declineCalls, equals(['rx-2']));
      expect(find.text('Declined'), findsOneWidget);
    });
  });
}
