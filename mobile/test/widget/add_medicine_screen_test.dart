import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/screens/add_medicine_screen.dart';

class FakeMedicineRepository extends MedicineRepository {
  bool addCalled = false;
  bool updateCalled = false;
  Map<String, dynamic>? capturedPayload;
  String? capturedId;

  FakeMedicineRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<MedicineModel> addMedicine(Map<String, dynamic> data) async {
    addCalled = true;
    capturedPayload = Map<String, dynamic>.from(data);
    return MedicineModel(
      id: 'med-new-1',
      name: data['name'] as String,
      dose: data['dose'] as String,
      frequency: data['frequency'] as String,
      times: List<String>.from(data['times'] as List),
      instructions: data['instructions'] as String?,
      startDate: data['start_date'] as String,
      endDate: data['end_date'] as String?,
      isActive: true,
    );
  }

  @override
  Future<MedicineModel> updateMedicine(
    String id,
    Map<String, dynamic> data,
  ) async {
    updateCalled = true;
    capturedId = id;
    capturedPayload = Map<String, dynamic>.from(data);
    return MedicineModel(
      id: id,
      name: data['name'] as String? ?? 'Metformin',
      dose: data['dose'] as String? ?? '500mg',
      frequency: data['frequency'] as String? ?? 'twice',
      times: data['times'] != null
          ? List<String>.from(data['times'] as List)
          : ['08:00', '20:00'],
      instructions: data['instructions'] as String?,
      startDate: data['start_date'] as String? ?? '2026-10-22',
      endDate: data['end_date'] as String?,
      isActive: true,
    );
  }
}

void main() {
  late FakeMedicineRepository fakeRepo;

  setUp(() {
    fakeRepo = FakeMedicineRepository();
  });

  Widget buildTestableWidget({
    MedicineModel? medicineToEdit,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        medicineRepositoryProvider.overrideWithValue(fakeRepo),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: AddMedicineScreen(medicineToEdit: medicineToEdit),
      ),
    );
  }

  group('AddMedicineScreen Form Validation & Rendering', () {
    void setPhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    testWidgets('renders all form fields properly in English',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      expect(find.text('Add Medicine'), findsOneWidget);
      expect(find.byKey(const Key('medicine_name_field')), findsOneWidget);
      expect(find.byKey(const Key('medicine_dose_field')), findsOneWidget);
      expect(find.byKey(const Key('medicine_frequency_field')), findsOneWidget);
      expect(find.byKey(const Key('add_time_button')), findsOneWidget);
      expect(find.byKey(const Key('medicine_instructions_field')), findsOneWidget);
      expect(find.byKey(const Key('medicine_start_date_field')), findsOneWidget);
      expect(find.byKey(const Key('medicine_end_date_field')), findsOneWidget);
      expect(find.byKey(const Key('medicine_save_button')), findsOneWidget);
      expect(find.text('Save Medicine'), findsOneWidget);
    });

    testWidgets('renders all form fields properly in Bangla',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget(locale: const Locale('bn')));
      await tester.pumpAndSettle();

      expect(find.text('নতুন ওষুধ যোগ করুন'), findsOneWidget);
      expect(find.text('ওষুধের নাম'), findsOneWidget);
      expect(find.text('ডোজের পরিমাণ'), findsOneWidget);
      expect(find.text('ওষুধ গ্রহণের মাত্রা'), findsOneWidget);
      expect(find.text('ওষুধ সংরক্ষণ করুন'), findsOneWidget);
    });

    testWidgets('shows validation errors when name and dose are empty',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('medicine_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Medicine name is required'), findsOneWidget);
      expect(find.text('Dose is required'), findsOneWidget);
      expect(fakeRepo.addCalled, isFalse);
    });

    testWidgets('shows validation error in Bangla when name and dose are empty',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget(locale: const Locale('bn')));
      await tester.pumpAndSettle();

      final saveButton = find.byKey(const Key('medicine_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('ওষুধের নাম আবশ্যক'), findsOneWidget);
      expect(find.text('ডোজের পরিমাণ আবশ্যক'), findsOneWidget);
      expect(fakeRepo.addCalled, isFalse);
    });

    testWidgets('shows validation error when all reminder times are deleted',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      // Delete the default initial reminder time chip
      final deleteIconFinder = find.descendant(
        of: find.byKey(const Key('time_chip_0')),
        matching: find.byIcon(Icons.close_rounded),
      );
      expect(deleteIconFinder, findsOneWidget);
      await tester.tap(deleteIconFinder);
      await tester.pumpAndSettle();

      // Fill name and dose
      await tester.enterText(
          find.byKey(const Key('medicine_name_field')), 'Paracetamol');
      await tester.enterText(
          find.byKey(const Key('medicine_dose_field')), '500mg');

      // Try to save
      final saveButton = find.byKey(const Key('medicine_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('time_validation_error')), findsOneWidget);
      expect(find.text('At least one reminder time is required'), findsOneWidget);
      expect(fakeRepo.addCalled, isFalse);
    });

    testWidgets('submitting valid data calls addMedicine on repository',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('medicine_name_field')), 'Metformin');
      await tester.enterText(
          find.byKey(const Key('medicine_dose_field')), '500mg');
      await tester.enterText(
          find.byKey(const Key('medicine_instructions_field')), 'After meal');

      final saveButton = find.byKey(const Key('medicine_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(fakeRepo.addCalled, isTrue);
      expect(fakeRepo.capturedPayload?['name'], 'Metformin');
      expect(fakeRepo.capturedPayload?['dose'], '500mg');
      expect(fakeRepo.capturedPayload?['instructions'], 'After meal');
      expect(fakeRepo.capturedPayload?['times'], contains('08:00'));
      expect(fakeRepo.capturedPayload?['frequency'], 'once');
      expect(fakeRepo.capturedPayload?['start_date'], isNotEmpty);
    });

    testWidgets('editing mode pre-populates existing medicine data and saves changes',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final existingMedicine = MedicineModel(
        id: 'med-001',
        name: 'Omeprazole',
        dose: '20mg',
        frequency: 'twice',
        times: ['07:30', '19:30'],
        instructions: 'Before breakfast and dinner',
        startDate: '2026-10-01',
        endDate: '2026-11-01',
        isActive: true,
      );

      await tester.pumpWidget(
        buildTestableWidget(medicineToEdit: existingMedicine),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Medicine'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.text('Omeprazole'), findsOneWidget);
      expect(find.text('20mg'), findsOneWidget);
      expect(find.text('Before breakfast and dinner'), findsOneWidget);

      // Modify dose
      await tester.enterText(
          find.byKey(const Key('medicine_dose_field')), '40mg');

      final saveButton = find.byKey(const Key('medicine_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(fakeRepo.updateCalled, isTrue);
      expect(fakeRepo.capturedId, 'med-001');
      expect(fakeRepo.capturedPayload?['name'], 'Omeprazole');
      expect(fakeRepo.capturedPayload?['dose'], '40mg');
    });

    testWidgets('quick instruction chips populate instructions field',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(buildTestableWidget());
      await tester.pumpAndSettle();

      final afterMealChip = find.text('After meal');
      await tester.ensureVisible(afterMealChip);
      await tester.tap(afterMealChip);
      await tester.pumpAndSettle();

      final instructionsField = tester.widget<TextFormField>(
        find.byKey(const Key('medicine_instructions_field')),
      );
      expect(instructionsField.controller?.text, 'After meal');
    });
  });
}
