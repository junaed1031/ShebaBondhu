import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/widgets/adherence_chart.dart';

class FakeAdherenceRepository extends MedicineRepository {
  WeeklyAdherenceResponseModel adherenceToReturn;
  bool shouldThrow;
  bool getAdherenceCalled = false;

  FakeAdherenceRepository({
    required this.adherenceToReturn,
    this.shouldThrow = false,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    getAdherenceCalled = true;
    if (shouldThrow) {
      throw Exception('Server error fetching adherence');
    }
    return adherenceToReturn;
  }
}

void main() {
  Widget buildTestableWidget({
    required FakeAdherenceRepository repo,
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
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: AdherenceChart(),
            ),
          ),
        ),
      ),
    );
  }

  group('AdherenceChart Widget Tests', () {
    testWidgets('shows loading state initially', (WidgetTester tester) async {
      final repo = FakeAdherenceRepository(
        adherenceToReturn: const WeeklyAdherenceResponseModel(
          days: [],
          averagePct: null,
        ),
      );

      // Pump without pumpAndSettle to catch loading
      await tester.pumpWidget(buildTestableWidget(repo: repo));

      expect(find.byKey(const Key('weekly_adherence_card')), findsOneWidget);
      expect(find.byKey(const Key('adherence_loading_state')), findsOneWidget);

      await tester.pumpAndSettle();
    });

    testWidgets('shows error state and retries on button tap',
        (WidgetTester tester) async {
      final repo = FakeAdherenceRepository(
        shouldThrow: true,
        adherenceToReturn: const WeeklyAdherenceResponseModel(
          days: [],
          averagePct: null,
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('adherence_error_state')), findsOneWidget);
      expect(find.text('Failed to load adherence data'), findsOneWidget);
      expect(find.byKey(const Key('adherence_retry_button')), findsOneWidget);

      // Now disable error and tap retry
      repo.shouldThrow = false;
      repo.adherenceToReturn = const WeeklyAdherenceResponseModel(
        days: [
          DayAdherenceModel(
            date: '2026-10-22',
            adherencePct: 100,
            status: 'green',
          ),
        ],
        averagePct: 100,
      );

      await tester.tap(find.byKey(const Key('adherence_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('adherence_error_state')), findsNothing);
      expect(find.byKey(const Key('weekly_adherence_percentage_text')),
          findsOneWidget);
      expect(find.text('Average: 100%'), findsOneWidget);
    });

    testWidgets('shows empty state when days list is empty',
        (WidgetTester tester) async {
      final repo = FakeAdherenceRepository(
        adherenceToReturn: const WeeklyAdherenceResponseModel(
          days: [],
          averagePct: null,
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('adherence_empty_state')), findsOneWidget);
      expect(
        find.text('No adherence data available for the last 7 days'),
        findsOneWidget,
      );
    });

    testWidgets('renders bar chart with 7 days and average percentage text',
        (WidgetTester tester) async {
      final repo = FakeAdherenceRepository(
        adherenceToReturn: const WeeklyAdherenceResponseModel(
          days: [
            DayAdherenceModel(
              date: '2026-10-22',
              adherencePct: 75,
              status: 'yellow',
            ),
            DayAdherenceModel(
              date: '2026-10-21',
              adherencePct: 100,
              status: 'green',
            ),
            DayAdherenceModel(
              date: '2026-10-20',
              adherencePct: 100,
              status: 'green',
            ),
            DayAdherenceModel(
              date: '2026-10-19',
              adherencePct: 50,
              status: 'yellow',
            ),
            DayAdherenceModel(
              date: '2026-10-18',
              adherencePct: 25,
              status: 'red',
            ),
            DayAdherenceModel(
              date: '2026-10-17',
              adherencePct: 100,
              status: 'green',
            ),
            DayAdherenceModel(
              date: '2026-10-16',
              adherencePct: 100,
              status: 'green',
            ),
          ],
          averagePct: 78.6,
        ),
      );

      await tester.pumpWidget(buildTestableWidget(repo: repo));
      await tester.pumpAndSettle();

      expect(find.text('Weekly Adherence'), findsOneWidget);
      expect(find.byKey(const Key('weekly_adherence_percentage_text')),
          findsOneWidget);
      expect(find.text('Average: 79%'), findsOneWidget);
    });
  });
}

