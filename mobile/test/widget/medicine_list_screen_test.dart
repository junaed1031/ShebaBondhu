import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';
import 'package:sheba_bondhu/features/medicine/screens/medicine_list_screen.dart';

class FakeListMedicineRepository extends MedicineRepository {
  List<MedicineModel> medicinesToReturn;
  bool shouldThrow;
  bool deactivateCalled = false;
  String? deactivatedId;

  TodayDosesResponseModel todayDosesToReturn = const TodayDosesResponseModel(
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
  );

  WeeklyAdherenceResponseModel adherenceToReturn =
      const WeeklyAdherenceResponseModel(
    days: [],
    averagePct: null,
  );

  FakeListMedicineRepository({
    this.medicinesToReturn = const [],
    this.shouldThrow = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    if (shouldThrow) {
      throw Exception('Network error fetching medicines');
    }
    return medicinesToReturn;
  }

  @override
  Future<MedicineModel> deactivateMedicine(String id) async {
    deactivateCalled = true;
    deactivatedId = id;
    final med = medicinesToReturn.firstWhere((m) => m.id == id);
    return med.copyWith(isActive: false);
  }

  @override
  Future<TodayDosesResponseModel> getTodayDoses() async {
    return todayDosesToReturn;
  }

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    return adherenceToReturn;
  }
}

class FakeReminderScheduler extends ReminderScheduler {
  bool scheduleTestReminderCalled = false;
  bool canExact;
  bool openSettingsCalled = false;

  FakeReminderScheduler({this.canExact = true});

  @override
  Future<void> scheduleTestReminder({
    String? languageCode,
    String? doseLogId,
  }) async {
    scheduleTestReminderCalled = true;
  }

  @override
  Future<bool> canScheduleExactAlarms() async {
    return canExact;
  }

  @override
  Future<void> openExactAlarmSettings() async {
    openSettingsCalled = true;
  }

  @override
  Future<int> rescheduleAll(
    List<MedicineModel> medicines, {
    List<DoseLogModel>? todayDoses,
    String? languageCode,
    DateTime? referenceNow,
  }) async {
    return medicines.length;
  }
}

void main() {
  Widget buildTestableWidget({
    required FakeListMedicineRepository repo,
    FakeReminderScheduler? scheduler,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        medicineRepositoryProvider.overrideWithValue(repo),
        if (scheduler != null)
          reminderSchedulerProvider.overrideWithValue(scheduler),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const MedicineListScreen(),
      ),
    );
  }

  group('MedicineListScreen Tests', () {
    testWidgets('shows empty state when no medicines exist',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(medicinesToReturn: []);
      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('medicine_list_empty')), findsOneWidget);
      expect(find.text('No medicines added yet'), findsOneWidget);
      expect(find.byKey(const Key('empty_add_medicine_button')), findsOneWidget);
      expect(find.byKey(const Key('add_medicine_fab')), findsOneWidget);
    });

    testWidgets('shows error state and retry button when fetching fails',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(shouldThrow: true);
      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('medicine_list_error')), findsOneWidget);
      expect(find.text('Failed to load medicines'), findsOneWidget);
      expect(find.byKey(const Key('medicine_list_retry_button')), findsOneWidget);

      // Now set shouldThrow = false and tap retry
      repo.shouldThrow = false;
      repo.medicinesToReturn = [
        MedicineModel(
          id: 'med-1',
          name: 'Metformin',
          dose: '500mg',
          frequency: 'twice',
          times: ['08:00', '20:00'],
          instructions: 'After meal',
          startDate: '2026-10-22',
          isActive: true,
        ),
      ];

      await tester.tap(find.byKey(const Key('medicine_list_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('medicine_list_error')), findsNothing);
      expect(find.text('Metformin'), findsOneWidget);
    });

    testWidgets('renders medicine cards with all details',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(
        medicinesToReturn: [
          MedicineModel(
            id: 'med-1',
            name: 'Metformin',
            dose: '500mg',
            frequency: 'twice',
            times: ['08:00', '20:00'],
            instructions: 'After meal',
            startDate: '2026-10-22',
            isActive: true,
          ),
          MedicineModel(
            id: 'med-2',
            name: 'Atorvastatin',
            dose: '10mg',
            frequency: 'once',
            times: ['21:00'],
            instructions: 'At bedtime',
            startDate: '2026-10-20',
            endDate: '2026-11-20',
            isActive: true,
          ),
        ],
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('medicine_card_med-1')), findsOneWidget);
      expect(find.byKey(const Key('medicine_card_med-2')), findsOneWidget);
      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('500mg'), findsOneWidget);
      expect(find.text('Atorvastatin'), findsOneWidget);
      expect(find.text('10mg'), findsOneWidget);
      expect(find.text('After meal'), findsOneWidget);
      expect(find.text('At bedtime'), findsOneWidget);
    });

    testWidgets('deactivate button opens confirmation dialog and confirms',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(
        medicinesToReturn: [
          MedicineModel(
            id: 'med-1',
            name: 'Metformin',
            dose: '500mg',
            frequency: 'twice',
            times: ['08:00', '20:00'],
            startDate: '2026-10-22',
            isActive: true,
          ),
        ],
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      final deactivateBtn =
          find.byKey(const Key('deactivate_medicine_button_med-1'));
      expect(deactivateBtn, findsOneWidget);
      await tester.tap(deactivateBtn);
      await tester.pumpAndSettle();

      // Verify dialog is shown
      expect(find.text('Deactivate Medicine'), findsOneWidget);
      expect(
        find.text(
            'Are you sure you want to deactivate Metformin? Future doses will no longer be scheduled.'),
        findsOneWidget,
      );

      // Tap confirm
      final confirmBtn = find.byKey(const Key('deactivate_confirm_button'));
      await tester.tap(confirmBtn);
      await tester.pumpAndSettle();

      expect(repo.deactivateCalled, isTrue);
      expect(repo.deactivatedId, 'med-1');
      expect(find.text('Medicine deactivated successfully'), findsOneWidget);
    });

    testWidgets('canceling deactivate dialog does not deactivate medicine',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(
        medicinesToReturn: [
          MedicineModel(
            id: 'med-1',
            name: 'Metformin',
            dose: '500mg',
            frequency: 'twice',
            times: ['08:00', '20:00'],
            startDate: '2026-10-22',
            isActive: true,
          ),
        ],
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('deactivate_medicine_button_med-1')));
      await tester.pumpAndSettle();

      // Tap cancel
      await tester.tap(find.byKey(const Key('deactivate_cancel_button')));
      await tester.pumpAndSettle();

      expect(repo.deactivateCalled, isFalse);
      expect(find.byKey(const Key('medicine_card_med-1')), findsOneWidget);
    });

    testWidgets(
        'shows test reminder button in debug mode and triggers reminder on tap',
        (WidgetTester tester) async {
      final repo = FakeListMedicineRepository(medicinesToReturn: []);
      final scheduler = FakeReminderScheduler();

      await tester.pumpWidget(
          buildTestableWidget(repo: repo, scheduler: scheduler));
      await tester.pumpAndSettle();

      final testBtn = find.byKey(const Key('test_reminder_button'));
      expect(testBtn, findsOneWidget);

      await tester.tap(testBtn);
      await tester.pumpAndSettle();

      expect(scheduler.scheduleTestReminderCalled, isTrue);
      expect(
        find.text('Test reminder scheduled for 10 seconds from now'),
        findsOneWidget,
      );
    });

    testWidgets(
        'shows exact alarm warning banner and button when exact alarm is disabled on Android',
        (WidgetTester tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        final repo = FakeListMedicineRepository(medicinesToReturn: []);
        final scheduler = FakeReminderScheduler(canExact: false);

        await tester.pumpWidget(
            buildTestableWidget(repo: repo, scheduler: scheduler));
        await tester.pumpAndSettle();

        expect(
            find.byKey(const Key('exact_alarm_warning_banner')), findsOneWidget);
        expect(find.text('Exact Alarms Disabled'), findsOneWidget);

        final settingsBtn =
            find.byKey(const Key('open_exact_alarm_settings_button'));
        expect(settingsBtn, findsOneWidget);

        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();

        expect(scheduler.openSettingsCalled, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
        'renders today doses grouped by Morning, Afternoon, Evening, and Night in time order with Taken action',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeListMedicineRepository(
        medicinesToReturn: [
          MedicineModel(
            id: 'med-1',
            name: 'Metformin',
            dose: '500mg',
            frequency: 'twice',
            times: ['08:00', '20:00'],
            startDate: '2026-10-22',
            isActive: true,
          ),
        ],
      );

      repo.todayDosesToReturn = const TodayDosesResponseModel(
        date: '2026-10-22',
        doses: [
          DoseLogModel(
            id: 'dose_morning_1',
            medicineId: 'med-1',
            medicineName: 'Metformin 500mg',
            dose: '500mg',
            scheduledTime: '08:00',
            status: 'pending',
            takenLate: false,
          ),
          DoseLogModel(
            id: 'dose_afternoon_1',
            medicineId: 'med-2',
            medicineName: 'Insulin',
            dose: '10 units',
            scheduledTime: '13:00',
            status: 'taken',
            takenLate: false,
          ),
          DoseLogModel(
            id: 'dose_evening_1',
            medicineId: 'med-3',
            medicineName: 'Vitamin D',
            dose: '1 capsule',
            scheduledTime: '18:00',
            status: 'missed',
            takenLate: false,
          ),
          DoseLogModel(
            id: 'dose_night_1',
            medicineId: 'med-1',
            medicineName: 'Metformin 500mg',
            dose: '500mg',
            scheduledTime: '21:00',
            status: 'pending',
            takenLate: false,
          ),
        ],
        summary: DoseSummaryModel(
          total: 4,
          taken: 1,
          missed: 1,
          pending: 2,
          due: 3,
          adherencePct: 33,
          adherenceStatus: 'red',
        ),
      );

      repo.adherenceToReturn = const WeeklyAdherenceResponseModel(
        days: [
          DayAdherenceModel(
            date: '2026-10-22',
            adherencePct: 33,
            status: 'red',
          ),
        ],
        averagePct: 33,
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      // Check section titles
      expect(find.text("Today's Schedule"), findsOneWidget);
      expect(find.text('My Medicine List'), findsOneWidget);

      // Check grouped headers
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('Afternoon'), findsOneWidget);
      expect(find.text('Evening'), findsOneWidget);
      expect(find.text('Night'), findsOneWidget);

      // Check medicine dose tiles
      expect(find.byKey(const Key('dose_tile_dose_morning_1')), findsOneWidget);
      expect(find.byKey(const Key('dose_tile_dose_afternoon_1')), findsOneWidget);
      expect(find.byKey(const Key('dose_tile_dose_evening_1')), findsOneWidget);
      expect(find.byKey(const Key('dose_tile_dose_night_1')), findsOneWidget);

      // Check Taken action buttons
      // Morning (pending): Taken button visible
      expect(
        find.byKey(const Key('dose_taken_button_dose_morning_1')),
        findsOneWidget,
      );
      // Afternoon (taken): Taken button hidden
      expect(
        find.byKey(const Key('dose_taken_button_dose_afternoon_1')),
        findsNothing,
      );
      // Evening (missed): Taken button visible
      expect(
        find.byKey(const Key('dose_taken_button_dose_evening_1')),
        findsOneWidget,
      );
      // Night (pending): Taken button visible
      expect(
        find.byKey(const Key('dose_taken_button_dose_night_1')),
        findsOneWidget,
      );

      // Check medicine list item from Slice 2.1 is present
      expect(find.byKey(const Key('medicine_card_med-1')), findsOneWidget);
    });
  });
}

