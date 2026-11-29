import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';
import 'package:sheba_bondhu/features/readings/screens/add_reading_screen.dart';

class FakeAddReadingRepository extends ReadingRepository {
  bool addCalled = false;
  Map<String, dynamic>? lastPayload;

  FakeAddReadingRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingModel> addReading(Map<String, dynamic> payload) async {
    addCalled = true;
    lastPayload = Map<String, dynamic>.from(payload);
    return ReadingModel(
      id: 'read-test-1',
      type: payload['type'] as String,
      value: (payload['value'] as num?)?.toDouble(),
      unit: (payload['unit'] as String?) ?? 'mmHg',
      systolic: payload['systolic'] as int?,
      diastolic: payload['diastolic'] as int?,
      context: payload['context'] as String?,
      measuredAt: payload['measured_at'] as String,
      notes: payload['notes'] as String?,
      createdAt: payload['measured_at'] as String,
    );
  }

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    return const ReadingListResponseModel(readings: [], trend: null);
  }
}

void main() {
  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildTestable({
    required FakeAddReadingRepository repo,
    ProviderContainer? container,
    Locale locale = const Locale('en'),
  }) {
    final app = MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: const AddReadingScreen(),
    );

    if (container != null) {
      return UncontrolledProviderScope(container: container, child: app);
    }
    return ProviderScope(
      overrides: [readingRepositoryProvider.overrideWithValue(repo)],
      child: app,
    );
  }

  group('AddReadingScreen Widget Tests', () {
    testWidgets('validates sugar range per unit (mg/dL vs mmol/L)',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeAddReadingRepository();
      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      // Out of range for mg/dL (10 < 20)
      await tester.enterText(find.byKey(const Key('sugar_value_field')), '10');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a value between 20 and 600 mg/dL'),
        findsOneWidget,
      );
      expect(repo.addCalled, isFalse);

      // Switch unit to mmol/L -> 10 becomes valid!
      await tester.tap(find.text('mmol/L'));
      await tester.pumpAndSettle();

      // Now enter 50 -> invalid for mmol/L (> 33.3)
      await tester.enterText(find.byKey(const Key('sugar_value_field')), '50');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Enter a value between 1.1 and 33.3 mmol/L'),
        findsOneWidget,
      );
      expect(repo.addCalled, isFalse);
    });

    testWidgets('accepts Bangla digits and submits normalized sugar reading',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeAddReadingRepository();
      await tester.pumpWidget(
        buildTestable(repo: repo, locale: const Locale('bn')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('mmol/L'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('sugar_value_field')),
        '৭.৫',
      );
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(repo.addCalled, isTrue);
      expect(repo.lastPayload?['type'], 'sugar');
      expect(repo.lastPayload?['value'], 7.5);
      expect(repo.lastPayload?['unit'], 'mmol/L');
    });

    testWidgets('remembers last used sugar unit across screen openings',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeAddReadingRepository();
      final container = ProviderContainer(
        overrides: [readingRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      // First screen instance selects mmol/L
      await tester.pumpWidget(buildTestable(repo: repo, container: container));
      await tester.pumpAndSettle();
      await tester.tap(find.text('mmol/L'));
      await tester.pumpAndSettle();

      // Re-mount a fresh AddReadingScreen in the same ProviderContainer
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(buildTestable(repo: repo, container: container));
      await tester.pumpAndSettle();

      final unitControl = tester.widget<SegmentedButton<String>>(
        find.byKey(const Key('sugar_unit_selector')),
      );
      expect(unitControl.selected, {'mmol/L'});
    });

    testWidgets('switches to Blood pressure, validates and submits Bangla digits',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeAddReadingRepository();
      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Blood pressure'));
      await tester.pumpAndSettle();

      // Invalid: systolic <= diastolic
      await tester.enterText(find.byKey(const Key('bp_systolic_field')), '৯০');
      await tester.enterText(find.byKey(const Key('bp_diastolic_field')), '৯০');
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Systolic must be greater than diastolic'),
        findsOneWidget,
      );
      expect(repo.addCalled, isFalse);

      // Valid Bangla BP
      await tester.enterText(
        find.byKey(const Key('bp_systolic_field')),
        '১৪০',
      );
      await tester.tap(find.byKey(const Key('save_reading_button')));
      await tester.pumpAndSettle();

      expect(repo.addCalled, isTrue);
      expect(repo.lastPayload?['type'], 'bp');
      expect(repo.lastPayload?['systolic'], 140);
      expect(repo.lastPayload?['diastolic'], 90);
    });
  });
}
