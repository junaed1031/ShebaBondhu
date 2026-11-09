import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';

class FakeTodayDosesRepository extends MedicineRepository {
  TodayDosesResponseModel responseToReturn;
  bool shouldThrow;
  bool getTodayDosesCalled = false;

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
}

void main() {
  Widget buildTestableWidget({
    required FakeTodayDosesRepository repo,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        medicineRepositoryProvider.overrideWithValue(repo),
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
      expect(find.byKey(const Key('todays_medicines_add_button')), findsOneWidget);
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
      expect(find.byKey(const Key('todays_medicines_retry_button')), findsOneWidget);

      // Turn off error and retry
      repo.shouldThrow = false;
      await tester.tap(find.byKey(const Key('todays_medicines_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('todays_medicines_error')), findsNothing);
      expect(find.byKey(const Key('todays_medicines_empty')), findsOneWidget);
    });

    testWidgets('renders today doses list in read-only mode without Taken button',
        (WidgetTester tester) async {
      final repo = FakeTodayDosesRepository(
        responseToReturn: const TodayDosesResponseModel(
          date: '2026-10-22',
          doses: [
            DoseLogModel(
              id: '20261022_0800_med-001',
              medicineId: 'med-001',
              medicineName: 'Metformin 500mg',
              scheduledTime: '08:00',
              status: 'taken',
              takenLate: false,
            ),
            DoseLogModel(
              id: '20261022_1400_med-002',
              medicineId: 'med-002',
              medicineName: 'Paracetamol',
              scheduledTime: '14:00',
              status: 'pending',
              takenLate: false,
            ),
            DoseLogModel(
              id: '20261022_2000_med-001',
              medicineId: 'med-001',
              medicineName: 'Metformin 500mg',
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

      // Check medicine names and status badges
      expect(find.text('Metformin 500mg'), findsNWidgets(2));
      expect(find.text('Paracetamol'), findsOneWidget);

      expect(find.text('Taken'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Missed'), findsOneWidget);

      // Verify that NO "Taken" action button exists (read-only for now)
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Taken'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Taken'), findsNothing);
      expect(find.widgetWithText(OutlinedButton, 'Taken'), findsNothing);
    });
  });
}

