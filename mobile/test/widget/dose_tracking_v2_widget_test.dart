import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/patient_medicine_status.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/dose_tile.dart';

class FakeDoseV2Repository extends MedicineRepository {
  TodayDosesResponseModel todayResponse;
  RecordDoseResponseModel? recordResponse;
  UndoDoseResponseModel? undoResponse;
  Object? recordError;
  Object? undoError;

  final List<Map<String, String?>> recordCalls = [];
  final List<String> undoCalls = [];

  FakeDoseV2Repository({
    required this.todayResponse,
    this.recordResponse,
    this.undoResponse,
    this.recordError,
    this.undoError,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async => todayResponse;

  @override
  Future<RecordDoseResponseModel> recordDose(
    String doseLogId, {
    String? takenAt,
  }) async {
    recordCalls.add({'dose_log_id': doseLogId, 'taken_at': takenAt});
    if (recordError != null) throw recordError!;
    return recordResponse ??
        RecordDoseResponseModel(
          id: doseLogId,
          status: 'taken',
          takenAt: takenAt ?? '2026-10-22T08:05:00+06:00',
          recordedAt: '2026-10-22T08:05:05+06:00',
          isLate: false,
          takenLate: false,
          recordedAfterAlert: false,
          canUndo: true,
        );
  }

  @override
  Future<UndoDoseResponseModel> undoDose(String doseLogId) async {
    undoCalls.add(doseLogId);
    if (undoError != null) throw undoError!;
    return undoResponse ??
        UndoDoseResponseModel(
          id: doseLogId,
          status: 'pending',
          takenAt: null,
          recordedAt: null,
          isLate: false,
          takenLate: false,
          recordedAfterAlert: false,
          canUndo: false,
          undoCount: 1,
        );
  }
}

void main() {
  Widget buildDoseApp({
    required FakeDoseV2Repository repo,
    required DateTime now,
    Widget? child,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        medicineRepositoryProvider.overrideWithValue(repo),
        doseClockProvider.overrideWithValue(() => now),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(
          body: SingleChildScrollView(
            child: child ?? const TodayMedicinesCard(),
          ),
        ),
      ),
    );
  }

  group('Dose Tracking v2 Widget Tests', () {
    testWidgets(
      'shows disabled "Available from 7:00 AM" before available_from, enabled "Taken" after, and hides button when taken',
      (WidgetTester tester) async {
        const earlyDose = DoseLogModel(
          id: 'dose-early',
          medicineId: 'med-1',
          medicineName: 'Metformin',
          dose: '500mg',
          scheduledTime: '08:00',
          scheduledDate: '2026-10-22',
          scheduledAt: '2026-10-22T08:00:00+06:00',
          availableFrom: '2026-10-22T07:00:00+06:00',
          status: 'pending',
        );
        const takenDose = DoseLogModel(
          id: 'dose-taken',
          medicineId: 'med-2',
          medicineName: 'Amlodipine',
          dose: '5mg',
          scheduledTime: '06:00',
          scheduledDate: '2026-10-22',
          scheduledAt: '2026-10-22T06:00:00+06:00',
          availableFrom: '2026-10-22T05:00:00+06:00',
          status: 'taken',
          takenAt: '2026-10-22T06:05:00+06:00',
          recordedAt: '2026-10-22T06:05:05+06:00',
          canUndo: true,
        );

        final repo = FakeDoseV2Repository(
          todayResponse: const TodayDosesResponseModel(
            date: '2026-10-22',
            doses: [earlyDose, takenDose],
            summary: DoseSummaryModel(
              total: 2,
              taken: 1,
              missed: 0,
              pending: 1,
              due: 1,
              adherencePct: 100,
              adherenceStatus: 'green',
            ),
          ),
        );

        // Before 07:00 AM -> early dose button is disabled with "Available from 7:00 AM"
        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 6, 30),
          ),
        );
        await tester.pumpAndSettle();

        final earlyBtn = tester.widget<FilledButton>(
          find.byKey(const Key('dose_taken_button_dose-early')),
        );
        expect(earlyBtn.onPressed, isNull);
        expect(find.text('Available from 7:00 AM'), findsOneWidget);
        expect(
          find.byKey(const Key('dose_taken_button_dose-taken')),
          findsNothing,
        );

        // At 07:15 AM -> early dose becomes available ("Taken")
        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 7, 15),
          ),
        );
        await tester.pumpAndSettle();

        final availableBtn = tester.widget<FilledButton>(
          find.byKey(const Key('dose_taken_button_dose-early')),
        );
        expect(availableBtn.onPressed, isNotNull);
        expect(find.text('Taken'), findsOneWidget);
      },
    );

    testWidgets(
      'Taken sheet shows 3 choices, submits taken_at, shows 10s Undo SnackBar that calls undo',
      (WidgetTester tester) async {
        final repo = FakeDoseV2Repository(
          todayResponse: const TodayDosesResponseModel(
            date: '2026-10-22',
            doses: [
              DoseLogModel(
                id: 'dose-1',
                medicineId: 'med-1',
                medicineName: 'Metformin',
                dose: '500mg',
                scheduledTime: '08:00',
                scheduledDate: '2026-10-22',
                scheduledAt: '2026-10-22T08:00:00+06:00',
                availableFrom: '2026-10-22T07:00:00+06:00',
                status: 'pending',
              ),
            ],
            summary: DoseSummaryModel(
              total: 1,
              taken: 0,
              missed: 0,
              pending: 1,
              due: 1,
              adherencePct: 0,
              adherenceStatus: 'red',
            ),
          ),
        );

        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 8, 25),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Taken -> bottom sheet opens
        await tester.tap(find.byKey(const Key('dose_taken_button_dose-1')));
        await tester.pumpAndSettle();

        expect(find.text('When did you take it?'), findsOneWidget);
        expect(find.byKey(const Key('taken_choice_just_now')), findsOneWidget);
        expect(
          find.text('At the scheduled time (8:00 AM)'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('taken_choice_another')), findsOneWidget);

        // Choose "At the scheduled time (8:00 AM)" and Confirm
        await tester.tap(find.byKey(const Key('taken_choice_scheduled')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
        await tester.pumpAndSettle();

        expect(repo.recordCalls.length, 1);
        expect(repo.recordCalls.first['dose_log_id'], 'dose-1');
        expect(
          repo.recordCalls.first['taken_at'],
          '2026-10-22T08:00:00+06:00',
        );

        // Verify 10s Undo SnackBar
        expect(find.text('Marked as taken.'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Tap Undo inside SnackBar
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(repo.undoCalls, ['dose-1']);
        expect(find.text('Pending'), findsOneWidget);
        expect(find.byKey(const Key('dose_taken_button_dose-1')), findsOneWidget);
      },
    );

    testWidgets(
      'Another time option validates range [available_from, now] and submits picked time',
      (WidgetTester tester) async {
        TimeOfDay? nextPickedTime = const TimeOfDay(hour: 6, minute: 30);
        const dose = DoseLogModel(
          id: 'dose-another',
          medicineId: 'med-1',
          medicineName: 'Metformin',
          dose: '500mg',
          scheduledTime: '08:00',
          scheduledDate: '2026-10-22',
          scheduledAt: '2026-10-22T08:00:00+06:00',
          availableFrom: '2026-10-22T07:00:00+06:00',
          status: 'pending',
        );

        final repo = FakeDoseV2Repository(
          todayResponse: const TodayDosesResponseModel(
            date: '2026-10-22',
            doses: [dose],
            summary: DoseSummaryModel(
              total: 1,
              taken: 0,
              missed: 0,
              pending: 1,
              due: 1,
              adherencePct: 0,
              adherenceStatus: 'red',
            ),
          ),
        );

        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 9, 0),
            child: DoseTile(
              dose: dose,
              timePicker: (_, _) async => nextPickedTime,
              onTaken: (takenAt) async {
                await repo.recordDose(dose.id, takenAt: takenAt);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('dose_taken_button_dose-another')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('taken_choice_another')));
        await tester.pumpAndSettle();

        expect(find.text('Allowed: 7:00 AM – 9:00 AM'), findsOneWidget);

        // Pick 6:30 AM (too early) -> shows inline error and disables confirm
        await tester.tap(
          find.byKey(const Key('taken_sheet_pick_time_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Time cannot be earlier than 7:00 AM'),
          findsOneWidget,
        );
        final disabledConfirm = tester.widget<FilledButton>(
          find.byKey(const Key('taken_sheet_confirm_button')),
        );
        expect(disabledConfirm.onPressed, isNull);

        // Pick 8:15 AM (valid) -> confirm enabled and submits
        nextPickedTime = const TimeOfDay(hour: 8, minute: 15);
        await tester.tap(
          find.byKey(const Key('taken_sheet_pick_time_button')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
        await tester.pumpAndSettle();

        expect(repo.recordCalls.length, 1);
        expect(
          repo.recordCalls.first['taken_at'],
          '2026-10-22T08:15:00+06:00',
        );
      },
    );

    testWidgets(
      'Taken dose with can_undo shows "Mark as not taken" menu & confirmation dialog; hides menu when can_undo is false',
      (WidgetTester tester) async {
        final repo = FakeDoseV2Repository(
          todayResponse: const TodayDosesResponseModel(
            date: '2026-10-22',
            doses: [
              DoseLogModel(
                id: 'dose-undoable',
                medicineId: 'med-1',
                medicineName: 'Metformin',
                scheduledTime: '08:00',
                scheduledDate: '2026-10-22',
                status: 'taken',
                takenAt: '2026-10-22T08:05:00+06:00',
                recordedAt: '2026-10-22T08:05:05+06:00',
                canUndo: true,
              ),
              DoseLogModel(
                id: 'dose-locked',
                medicineId: 'med-2',
                medicineName: 'Napa',
                scheduledTime: '12:00',
                scheduledDate: '2026-10-22',
                status: 'taken',
                takenAt: '2026-10-22T12:05:00+06:00',
                recordedAt: '2026-10-22T12:05:05+06:00',
                canUndo: false,
              ),
            ],
            summary: DoseSummaryModel(
              total: 2,
              taken: 2,
              missed: 0,
              pending: 0,
              due: 2,
              adherencePct: 100,
              adherenceStatus: 'green',
            ),
          ),
        );

        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 12, 30),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('dose_menu_button_dose-undoable')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('dose_menu_button_dose-locked')),
          findsNothing,
        );

        // Open menu -> tap "Mark as not taken" -> confirm dialog
        await tester.tap(
          find.byKey(const Key('dose_menu_button_dose-undoable')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('dose_undo_menu_item_dose-undoable')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Mark as not taken?'), findsOneWidget);
        await tester.tap(find.byKey(const Key('dose_undo_confirm_button')));
        await tester.pumpAndSettle();

        expect(repo.undoCalls, ['dose-undoable']);
        expect(find.text('Marked as not taken.'), findsOneWidget);
      },
    );

    testWidgets(
      'handles 422 TOO_EARLY, FUTURE_TIME, and UNDO_LIMIT with friendly messages',
      (WidgetTester tester) async {
        final repo = FakeDoseV2Repository(
          todayResponse: const TodayDosesResponseModel(
            date: '2026-10-22',
            doses: [
              DoseLogModel(
                id: 'dose-err',
                medicineId: 'med-1',
                medicineName: 'Metformin',
                scheduledTime: '08:00',
                scheduledDate: '2026-10-22',
                scheduledAt: '2026-10-22T08:00:00+06:00',
                availableFrom: '2026-10-22T07:00:00+06:00',
                status: 'pending',
              ),
              DoseLogModel(
                id: 'dose-undo-limit',
                medicineId: 'med-2',
                medicineName: 'Napa',
                scheduledTime: '08:00',
                scheduledDate: '2026-10-22',
                status: 'taken',
                takenAt: '2026-10-22T08:05:00+06:00',
                canUndo: true,
              ),
            ],
            summary: DoseSummaryModel(
              total: 2,
              taken: 1,
              missed: 0,
              pending: 1,
              due: 2,
              adherencePct: 50,
              adherenceStatus: 'yellow',
            ),
          ),
          recordError: const ApiException(
            code: 'TOO_EARLY',
            message: 'Too early',
            details: {'available_from': '2026-10-22T07:00:00+06:00'},
            statusCode: 422,
          ),
          undoError: const ApiException(
            code: 'UNDO_LIMIT',
            message: 'Limit exceeded',
            statusCode: 422,
          ),
        );

        await tester.pumpWidget(
          buildDoseApp(
            repo: repo,
            now: DateTime(2026, 10, 22, 8, 10),
          ),
        );
        await tester.pumpAndSettle();

        // 1. TOO_EARLY
        await tester.tap(find.byKey(const Key('dose_taken_button_dose-err')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Too early to mark this dose. Available from 7:00 AM.'),
          findsOneWidget,
        );

        // 2. FUTURE_TIME
        repo.recordError = const ApiException(
          code: 'FUTURE_TIME',
          message: 'Future time',
          statusCode: 422,
        );
        await tester.tap(find.byKey(const Key('dose_taken_button_dose-err')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Taken time cannot be in the future.'),
          findsOneWidget,
        );

        // 3. UNDO_LIMIT
        await tester.tap(
          find.byKey(const Key('dose_menu_button_dose-undo-limit')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('dose_undo_menu_item_dose-undo-limit')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dose_undo_confirm_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Undo limit reached for this dose.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Guardian dashboard dose rows display all v2 chips and recorded_at for recorded-later doses',
      (WidgetTester tester) async {
        const doses = [
          GuardianDoseItemModel(
            medicineName: 'Metformin',
            dose: '500mg',
            scheduledTime: '08:00',
            status: 'taken',
            takenAt: '2026-10-22T08:05:00+06:00',
            recordedAt: '2026-10-22T08:05:05+06:00',
            isLate: false,
          ),
          GuardianDoseItemModel(
            medicineName: 'Amlodipine',
            dose: '5mg',
            scheduledTime: '09:00',
            status: 'taken',
            takenAt: '2026-10-22T09:40:00+06:00',
            recordedAt: '2026-10-22T09:40:05+06:00',
            isLate: true,
          ),
          GuardianDoseItemModel(
            medicineName: 'Gliclazide',
            dose: '80mg',
            scheduledTime: '08:00',
            status: 'taken',
            takenAt: '2026-10-22T08:05:00+06:00',
            recordedAt: '2026-10-22T09:15:00+06:00',
            isLate: false,
            recordedAfterAlert: true,
          ),
          GuardianDoseItemModel(
            medicineName: 'Losartan',
            dose: '50mg',
            scheduledTime: '14:00',
            status: 'missed',
          ),
          GuardianDoseItemModel(
            medicineName: 'Atorvastatin',
            dose: '10mg',
            scheduledTime: '22:00',
            status: 'pending',
          ),
        ];

        await tester.pumpWidget(
          const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: Scaffold(
              body: SingleChildScrollView(
                child: PatientTodayDosesCard(doses: doses),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Taken 8:05 AM'), findsOneWidget);
        expect(find.text('Taken late 9:40 AM'), findsOneWidget);
        expect(
          find.text('Taken 8:05 AM (recorded later)'),
          findsOneWidget,
        );
        expect(find.text('Recorded at 9:15 AM'), findsOneWidget);
        expect(find.text('Missed'), findsOneWidget);
        expect(find.text('Pending'), findsOneWidget);
      },
    );
  });
}
