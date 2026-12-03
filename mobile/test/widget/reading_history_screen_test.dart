import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';
import 'package:sheba_bondhu/features/readings/screens/reading_history_screen.dart';

class FakeReadingHistoryRepository extends ReadingRepository {
  bool shouldThrow = false;
  final List<(String?, int)> calls = [];
  ReadingListResponseModel sugarResponse;
  ReadingListResponseModel bpResponse;

  FakeReadingHistoryRepository({
    required this.sugarResponse,
    required this.bpResponse,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    calls.add((type, days));
    if (shouldThrow) {
      throw Exception('Network error');
    }
    if (type == 'bp') {
      return bpResponse;
    }
    return sugarResponse;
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
    required FakeReadingHistoryRepository repo,
    Locale locale = const Locale('en'),
  }) {
    return ProviderScope(
      overrides: [
        readingRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: const ReadingHistoryScreen(),
      ),
    );
  }

  final sampleSugar = ReadingListResponseModel(
    readings: const [
      ReadingModel(
        id: 's1',
        type: 'sugar',
        value: 10.0,
        unit: 'mmol/L',
        context: 'after_meal',
        measuredAt: '2026-10-22T14:00:00+06:00',
        createdAt: '2026-10-22T14:02:00+06:00',
      ),
      ReadingModel(
        id: 's2',
        type: 'sugar',
        value: 144.0,
        unit: 'mg/dL',
        context: 'fasting',
        measuredAt: '2026-10-21T07:30:00+06:00',
        createdAt: '2026-10-21T07:32:00+06:00',
      ),
    ],
    trend: const ReadingTrendModel(
      type: 'sugar',
      unit: 'mmol/L',
      count: 2,
      average: 9.0,
      min: 8.0,
      max: 10.0,
      direction: 'up',
    ),
  );

  final sampleBp = ReadingListResponseModel(
    readings: const [
      ReadingModel(
        id: 'b1',
        type: 'bp',
        unit: 'mmHg',
        systolic: 140,
        diastolic: 90,
        measuredAt: '2026-10-22T08:00:00+06:00',
        createdAt: '2026-10-22T08:05:00+06:00',
      ),
      ReadingModel(
        id: 'b2',
        type: 'bp',
        unit: 'mmHg',
        systolic: 130,
        diastolic: 85,
        measuredAt: '2026-10-20T09:00:00+06:00',
        createdAt: '2026-10-20T09:05:00+06:00',
      ),
    ],
    trend: const ReadingTrendModel(
      type: 'bp',
      unit: 'mmHg',
      count: 2,
      average: 135.0,
      min: 130.0,
      max: 140.0,
      diastolic: DiastolicStatsModel(average: 87.5, min: 85.0, max: 90.0),
      direction: 'up',
    ),
  );

  group('ReadingHistoryScreen Widget Tests', () {
    testWidgets('renders grouped-by-day list, sugar axis unit, and filters',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeReadingHistoryRepository(
        sugarResponse: sampleSugar,
        bpResponse: sampleBp,
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      // Grouped by two days
      expect(find.byKey(const Key('reading_day_group_2026-10-22')), findsOneWidget);
      expect(find.byKey(const Key('reading_day_group_2026-10-21')), findsOneWidget);
      expect(find.byKey(const Key('trend_line_chart')), findsOneWidget);
      // Latest sugar reading is in mmol/L, so chart Y-axis uses mmol/L
      expect(find.text('Sugar (mmol/L)'), findsOneWidget);

      // Switch to 30 days
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, ('sugar', 30));

      // Switch to Blood pressure
      await tester.tap(find.text('Blood pressure'));
      await tester.pumpAndSettle();
      expect(repo.calls.last, ('bp', 30));
      expect(find.text('140/90 mmHg'), findsOneWidget);
      expect(find.text('BP (mmHg)'), findsOneWidget);
      expect(find.text('Systolic'), findsOneWidget);
      expect(find.text('Diastolic'), findsOneWidget);

      // StatusChip shows High for the 140/90 mmHg reading
      expect(find.text('Normal'), findsNothing);
      expect(find.text('High'), findsWidgets);
      expect(find.text('Low'), findsNothing);
    });

    testWidgets('shows empty state when no readings exist',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeReadingHistoryRepository(
        sugarResponse: const ReadingListResponseModel(
          readings: [],
          trend: ReadingTrendModel(type: 'sugar', count: 0),
        ),
        bpResponse: const ReadingListResponseModel(readings: [], trend: null),
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('trend_chart_empty_state')), findsOneWidget);
      expect(find.byKey(const Key('reading_history_empty')), findsOneWidget);
      expect(find.text('No readings recorded in this period'), findsOneWidget);
    });

    testWidgets('shows error state and retries', (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeReadingHistoryRepository(
        sugarResponse: sampleSugar,
        bpResponse: sampleBp,
      )..shouldThrow = true;

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reading_history_error')), findsOneWidget);
      repo.shouldThrow = false;

      await tester.tap(find.byKey(const Key('reading_history_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reading_history_error')), findsNothing);
      expect(find.byKey(const Key('reading_day_group_2026-10-22')), findsOneWidget);
    });

    testWidgets('displays Bangla digits when locale is bn',
        (WidgetTester tester) async {
      setPhoneViewport(tester);
      final repo = FakeReadingHistoryRepository(
        sugarResponse: sampleSugar,
        bpResponse: sampleBp,
      );

      await tester.pumpWidget(
        buildTestable(repo: repo, locale: const Locale('bn')),
      );
      await tester.pumpAndSettle();

      expect(find.text('১০ mmol/L'), findsOneWidget);
      expect(find.text('১৪৪ mg/dL'), findsOneWidget);
    });
  });
}
