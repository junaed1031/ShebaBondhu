import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/screens/medicine_list_screen.dart';

class FakeListMedicineRepository extends MedicineRepository {
  List<MedicineModel> medicinesToReturn;
  bool shouldThrow;
  bool deactivateCalled = false;
  String? deactivatedId;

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
}

void main() {
  Widget buildTestableWidget({
    required FakeListMedicineRepository repo,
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
  });
}

