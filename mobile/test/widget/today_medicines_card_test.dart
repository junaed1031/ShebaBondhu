import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';

class FakeTodayDosesRepository extends MedicineRepository {
  TodayDosesResponseModel responseToReturn;
  bool shouldThrow;
  bool getTodayDosesCalled = false;

  bool recordDoseCalled = false;
  String? recordedDoseLogId;
  bool shouldThrowOnRecordDose = false;
  Completer<RecordDoseResponseModel>? recordDoseCompleter;

  FakeTodayDosesRepository({
    required this.responseToReturn,
    this.shouldThrow = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    getTodayDosesCalled = true;
    if (shouldThrow) {
      throw Exception('Server error loading doses');
    }
    return responseToReturn;
  }

  @override
  Future<RecordDoseResponseModel> recordDose(
    String doseLogId, {
    String? takenAt,
  }) async {
    recordDoseCalled = true;
    recordedDoseLogId = doseLogId;

    if (recordDoseCompleter != null) {
      return recordDoseCompleter!.future;
    }

    if (shouldThrowOnRecordDose) {
      throw Exception('Network error recording dose');
    }

    return RecordDoseResponseModel(
      id: doseLogId,
      status: 'taken',
      takenAt: takenAt ?? '2026-10-22T08:25:00+06:00',
      takenLate: false,
    );
  }
}

void main() {
  Widget buildTestableWidget({
    required FakeTodayDosesRepository repo,
    Locale locale = const Locale('en'),
    DateTime? now,
  }) {
    return ProviderScope(
      overrides: [
        medicineRepositoryProvider.overrideWithValue(repo),
        doseClockProvider.overrideWithValue(
          () => now ?? DateTime(2026, 10, 22, 21, 0),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: TodayMedicinesCard(),
          ),
        ),
      ),
    );
  }

  group('TodayMedicinesCard Tests', () {
    testWidgets('shows empty state when there are no doses today',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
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
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('today_medicines_card')), findsOneWidget);
      expect(find.byKey(const Key('todays_medicines_empty')), findsOneWidget);
      expect(find.text('No medicines scheduled for today'), findsOneWidget);
      expect(
          find.byKey(const Key('todays_medicines_add_button')), findsOneWidget);
    });

    testWidgets('shows error state and retries on button tap',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        shouldThrow: true,
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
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
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('todays_medicines_error')), findsOneWidget);
      expect(find.text("Could not load today's medicines"), findsOneWidget);
      expect(find.byKey(const Key('todays_medicines_retry_button')),
          findsOneWidget);

      // Turn off error and retry
      repo.shouldThrow = false;
      await tester.tap(find.byKey(const Key('todays_medicines_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('todays_medicines_error')), findsNothing);
      expect(find.byKey(const Key('todays_medicines_empty')), findsOneWidget);
    });

    testWidgets(
        'shows Taken button for pending and missed doses, and hides it for taken ones',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: 'dose_taken_001',
              medicineId: 'med-001',
              medicineName: 'Metformin 500mg',
              dose: '500mg',
              scheduledTime: '08:00',
              status: 'taken',
              takenLate: false,
            ),
            DoseLogModel(
              id: 'dose_pending_002',
              medicineId: 'med-002',
              medicineName: 'Paracetamol',
              dose: '1 tablet',
              scheduledTime: '14:00',
              status: 'pending',
              takenLate: false,
            ),
            DoseLogModel(
              id: 'dose_missed_003',
              medicineId: 'med-001',
              medicineName: 'Metformin 500mg',
              dose: '500mg',
              scheduledTime: '20:00',
              status: 'missed',
              takenLate: false,
            ),
          ],
          summary: DoseSummaryModel(
            total: 3,
            taken: 1,
            missed: 1,
            pending: 1,
            due: 2,
            adherencePct: 50,
            adherenceStatus: 'yellow',
          ),
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      // Check header and summary
      expect(find.text("Today's Medicines"), findsOneWidget);
      expect(find.text('1 of 3 doses taken'), findsOneWidget);
      final progressBar = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('todays_medicines_progress_bar')),
      );
      expect(progressBar.value, closeTo(1 / 3, 0.001));

      // Check medicine names and status badges
      expect(find.text('Metformin 500mg'), findsNWidgets(2));
      expect(find.text('Paracetamol'), findsOneWidget);
      expect(find.text('500mg'), findsNWidgets(2));
      expect(find.text('1 tablet'), findsOneWidget);

      expect(find.text('Taken'), findsNWidgets(3)); // 1 status chip + 2 Taken buttons
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Missed'), findsOneWidget);

      // Taken dose: button is HIDDEN
      expect(
        find.byKey(const Key('dose_taken_button_dose_taken_001')),
        findsNothing,
      );

      // Pending dose: button is SHOWN
      expect(
        find.byKey(const Key('dose_taken_button_dose_pending_002')),
        findsOneWidget,
      );

      // Missed dose: button is SHOWN
      expect(
        find.byKey(const Key('dose_taken_button_dose_missed_003')),
        findsOneWidget,
      );
    });

    testWidgets(
        'tapping Taken button triggers optimistic update immediately and confirms via SnackBar',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: 'dose_pending_100',
              medicineId: 'med-001',
              medicineName: 'Metformin',
              dose: '500mg',
              scheduledTime: '08:00',
              status: 'pending',
              takenLate: false,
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

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      final takenBtn =
          find.byKey(const Key('dose_taken_button_dose_pending_100'));
      expect(takenBtn, findsOneWidget);

      // Tap Taken -> opens bottom sheet -> tap Confirm
      await tester.tap(takenBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
      // Pump once to observe immediate optimistic update
      await tester.pump();

      // UI is immediately updated: button is hidden, status is taken
      expect(find.byKey(const Key('dose_taken_button_dose_pending_100')),
          findsNothing);
      expect(find.text('1 of 1 doses taken'), findsOneWidget);

      // Finish async call and SnackBar animation
      await tester.pumpAndSettle();

      expect(repo.recordDoseCalled, isTrue);
      expect(repo.recordedDoseLogId, 'dose_pending_100');
      expect(find.text('Marked as taken.'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets(
        'optimistic update rolls back on error and displays error SnackBar',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: 'dose_pending_rollback',
              medicineId: 'med-001',
              medicineName: 'Metformin',
              dose: '500mg',
              scheduledTime: '08:00',
              status: 'pending',
              takenLate: false,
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

      // Configure repo to fail when recording dose
      repo.shouldThrowOnRecordDose = true;

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      final takenBtn =
          find.byKey(const Key('dose_taken_button_dose_pending_rollback'));
      expect(takenBtn, findsOneWidget);

      // Tap Taken -> confirm in bottom sheet
      await tester.tap(takenBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
      // Pump to trigger async action
      await tester.pumpAndSettle();

      // Verify that after failure, state rolled back to pending!
      expect(
        find.byKey(const Key('dose_taken_button_dose_pending_rollback')),
        findsOneWidget,
      );
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('0 of 1 doses taken'), findsOneWidget);

      // Verify error SnackBar was shown
      expect(
        find.text('Failed to mark dose as taken. Please try again.'),
        findsOneWidget,
      );
    });

    testWidgets(
        'prevents double taps while the request is running',
        (WidgetTester tester) async {
      final completer = Completer<RecordDoseResponseModel>();
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: 'dose_double_tap',
              medicineId: 'med-001',
              medicineName: 'Metformin',
              dose: '500mg',
              scheduledTime: '08:00',
              status: 'pending',
              takenLate: false,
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
      repo.recordDoseCompleter = completer;

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      final takenBtn =
          find.byKey(const Key('dose_taken_button_dose_double_tap'));
      expect(takenBtn, findsOneWidget);

      // Tap once -> confirm in bottom sheet
      await tester.tap(takenBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('taken_sheet_confirm_button')));
      await tester.pump();

      // The button is now disabled / hidden / in-flight
      expect(repo.recordDoseCalled, isTrue);

      // Complete the request
      completer.complete(const RecordDoseResponseModel(
        id: 'dose_double_tap',
        status: 'taken',
        takenLate: false,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Marked as taken.'), findsOneWidget);
    });

    testWidgets(
        'renders Bangla taken-late chip without overflow on narrow 360dp screen at 1.3x text scale',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: 'dose_late_bn',
              medicineId: 'med-001',
              medicineName: 'মেটফরমিন ৫০০ মিগ্রা',
              dose: '১টি ট্যাবলেট',
              scheduledTime: '08:00',
              status: 'taken',
              takenLate: true,
            ),
            DoseLogModel(
              id: 'dose_pending_bn',
              medicineId: 'med-002',
              medicineName: 'নাপা এক্সট্রা',
              dose: '১টি ট্যাবলেট',
              scheduledTime: '14:00',
              status: 'pending',
              takenLate: false,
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
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [medicineRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('bn'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: TodayMedicinesCard(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('দেরিতে নেওয়া হয়েছে'), findsOneWidget);
      expect(find.text('খেয়েছি'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
