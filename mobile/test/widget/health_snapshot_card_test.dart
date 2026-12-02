import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/home/widgets/health_snapshot.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';

class FakeSnapshotRepository extends ReadingRepository {
  ReadingListResponseModel sugarResponse;
  ReadingListResponseModel bpResponse;
  bool shouldThrow = false;

  FakeSnapshotRepository({
    required this.sugarResponse,
    required this.bpResponse,
  }) : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    if (shouldThrow) {
      throw Exception('Failed to fetch');
    }
    return type == 'bp' ? bpResponse : sugarResponse;
  }
}

void main() {
  Widget buildTestable({
    required FakeSnapshotRepository repo,
    Locale locale = const Locale('en'),
  }) {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            body: SingleChildScrollView(
              child: HealthSnapshotCard(),
            ),
          ),
        ),
        GoRoute(
          path: '/readings',
          builder: (context, state) =>
              const Scaffold(body: Text('Readings History Route')),
        ),
        GoRoute(
          path: '/readings/add',
          builder: (context, state) =>
              const Scaffold(body: Text('Add Reading Route')),
        ),
      ],
    );

    return ProviderScope(
      overrides: [readingRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        routerConfig: router,
      ),
    );
  }

  group('HealthSnapshotCard Widget Tests', () {
    testWidgets('shows "No readings yet" and Add reading button when empty',
        (WidgetTester tester) async {
      final repo = FakeSnapshotRepository(
        sugarResponse: const ReadingListResponseModel(readings: [], trend: null),
        bpResponse: const ReadingListResponseModel(readings: [], trend: null),
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('health_snapshot_empty')), findsOneWidget);
      expect(find.text('No readings yet'), findsOneWidget);
      expect(find.byKey(const Key('health_snapshot_add_button')), findsOneWidget);
    });

    testWidgets('shows latest sugar, latest BP, trend arrows, and no diagnostic labels',
        (WidgetTester tester) async {
      final repo = FakeSnapshotRepository(
        sugarResponse: const ReadingListResponseModel(
          readings: [
            ReadingModel(
              id: 's-1',
              type: 'sugar',
              value: 7.5,
              unit: 'mmol/L',
              measuredAt: '2026-10-22T07:00:00+06:00',
              createdAt: '2026-10-22T07:01:00+06:00',
            ),
          ],
          trend: ReadingTrendModel(
            type: 'sugar',
            unit: 'mmol/L',
            count: 2,
            direction: 'up',
          ),
        ),
        bpResponse: const ReadingListResponseModel(
          readings: [
            ReadingModel(
              id: 'b-1',
              type: 'bp',
              unit: 'mmHg',
              systolic: 135,
              diastolic: 85,
              measuredAt: '2026-10-22T08:30:00+06:00',
              createdAt: '2026-10-22T08:31:00+06:00',
            ),
          ],
          trend: ReadingTrendModel(
            type: 'bp',
            unit: 'mmHg',
            count: 2,
            direction: 'down',
          ),
        ),
      );

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('health_snapshot_content')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('snapshot_sugar_row')),
          matching: find.text('7.5'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('snapshot_sugar_row')),
          matching: find.text('mmol/L'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('snapshot_bp_row')),
          matching: find.text('135/85'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('snapshot_bp_row')),
          matching: find.text('mmHg'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sugar_trend_icon')), findsOneWidget);
      expect(find.byKey(const Key('bp_trend_icon')), findsOneWidget);
      expect(find.byIcon(Icons.trending_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.trending_down_rounded), findsOneWidget);

      // Navigate to Readings history
      await tester.tap(find.byKey(const Key('health_snapshot_readings_button')));
      await tester.pumpAndSettle();
      expect(find.text('Readings History Route'), findsOneWidget);
    });

    testWidgets('shows error state and retries on button tap',
        (WidgetTester tester) async {
      final repo = FakeSnapshotRepository(
        sugarResponse: const ReadingListResponseModel(readings: [], trend: null),
        bpResponse: const ReadingListResponseModel(readings: [], trend: null),
      )..shouldThrow = true;

      await tester.pumpWidget(buildTestable(repo: repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('health_snapshot_error')), findsOneWidget);
      expect(find.byKey(const Key('health_snapshot_retry_button')), findsOneWidget);

      repo.shouldThrow = false;
      await tester.tap(find.byKey(const Key('health_snapshot_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('health_snapshot_error')), findsNothing);
      expect(find.byKey(const Key('health_snapshot_empty')), findsOneWidget);
    });
  });
}
