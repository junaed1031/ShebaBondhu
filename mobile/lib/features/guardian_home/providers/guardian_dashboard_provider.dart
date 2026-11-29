import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_repository.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

/// Increments whenever a foreground missed_dose or dose_taken_late push arrives
/// for a guardian so any mounted guardian dashboard refreshes.
class GuardianPushRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void trigger() {
    state = state + 1;
  }
}

final guardianPushRefreshProvider =
    NotifierProvider<GuardianPushRefreshNotifier, int>(
  () => GuardianPushRefreshNotifier(),
);

/// Selected trend window (7 or 30 days) per patient in the guardian dashboard.
class GuardianReadingsDaysNotifier extends Notifier<int> {
  final String patientId;

  GuardianReadingsDaysNotifier(this.patientId);

  @override
  int build() => 7;

  void setDays(int days) {
    if ((days == 7 || days == 30) && state != days) {
      state = days;
    }
  }
}

final guardianReadingsDaysProvider = NotifierProvider.autoDispose
    .family<GuardianReadingsDaysNotifier, int, String>(
  (patientId) => GuardianReadingsDaysNotifier(patientId),
);

/// Fetches today's medicine status, doses, latest readings, weekly adherence,
/// and WhatsApp URL for a patient.
class GuardianPatientStatusNotifier
    extends AsyncNotifier<GuardianPatientStatusModel> {
  final String patientId;

  GuardianPatientStatusNotifier(this.patientId);

  @override
  FutureOr<GuardianPatientStatusModel> build() async {
    final repo = ref.watch(guardianDashboardRepositoryProvider);
    return repo.getPatientStatus(patientId);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(guardianDashboardRepositoryProvider);
      return repo.getPatientStatus(patientId);
    });
  }
}

final guardianPatientStatusProvider = AsyncNotifierProvider.autoDispose.family<
    GuardianPatientStatusNotifier, GuardianPatientStatusModel, String>(
  (patientId) => GuardianPatientStatusNotifier(patientId),
  retry: (retryCount, error) => null,
);

class GuardianPatientReadingsData {
  final ReadingListResponseModel sugar;
  final ReadingListResponseModel bp;
  final int days;

  const GuardianPatientReadingsData({
    required this.sugar,
    required this.bp,
    required this.days,
  });
}

/// Fetches sugar and BP readings + trends for a patient across 7 or 30 days.
class GuardianPatientReadingsNotifier
    extends AsyncNotifier<GuardianPatientReadingsData> {
  final String patientId;

  GuardianPatientReadingsNotifier(this.patientId);

  @override
  FutureOr<GuardianPatientReadingsData> build() async {
    final days = ref.watch(guardianReadingsDaysProvider(patientId));
    final repo = ref.watch(guardianDashboardRepositoryProvider);
    return _fetchReadings(repo, days);
  }

  Future<GuardianPatientReadingsData> _fetchReadings(
    GuardianDashboardRepository repo,
    int days,
  ) async {
    final results = await Future.wait([
      repo.getPatientReadings(
        patientId: patientId,
        type: 'sugar',
        days: days,
      ),
      repo.getPatientReadings(
        patientId: patientId,
        type: 'bp',
        days: days,
      ),
    ]);
    return GuardianPatientReadingsData(
      sugar: results[0],
      bp: results[1],
      days: days,
    );
  }

  Future<void> refresh() async {
    final days = ref.read(guardianReadingsDaysProvider(patientId));
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(guardianDashboardRepositoryProvider);
      return _fetchReadings(repo, days);
    });
  }
}

final guardianPatientReadingsProvider = AsyncNotifierProvider.autoDispose.family<
    GuardianPatientReadingsNotifier, GuardianPatientReadingsData, String>(
  (patientId) => GuardianPatientReadingsNotifier(patientId),
  retry: (retryCount, error) => null,
);

class GuardianAlertsState {
  final List<GuardianAlertItemModel> alerts;
  final String? nextCursor;
  final bool isLoadingMore;
  final Object? loadMoreError;

  const GuardianAlertsState({
    required this.alerts,
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  GuardianAlertsState copyWith({
    List<GuardianAlertItemModel>? alerts,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return GuardianAlertsState(
      alerts: alerts ?? this.alerts,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

/// Fetches and paginates alert history for a patient.
class GuardianPatientAlertsNotifier
    extends AsyncNotifier<GuardianAlertsState> {
  final String patientId;
  static const int pageLimit = 20;

  GuardianPatientAlertsNotifier(this.patientId);

  @override
  FutureOr<GuardianAlertsState> build() async {
    final repo = ref.watch(guardianDashboardRepositoryProvider);
    final res = await repo.getPatientAlerts(
      patientId: patientId,
      limit: pageLimit,
    );
    return GuardianAlertsState(
      alerts: res.alerts,
      nextCursor: res.nextCursor,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(guardianDashboardRepositoryProvider);
      final res = await repo.getPatientAlerts(
        patientId: patientId,
        limit: pageLimit,
      );
      return GuardianAlertsState(
        alerts: res.alerts,
        nextCursor: res.nextCursor,
      );
    });
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) {
      return;
    }

    state = AsyncValue.data(
      current.copyWith(isLoadingMore: true, clearLoadMoreError: true),
    );

    try {
      final repo = ref.read(guardianDashboardRepositoryProvider);
      final res = await repo.getPatientAlerts(
        patientId: patientId,
        limit: pageLimit,
        cursor: current.nextCursor,
      );

      final existingIds = current.alerts.map((a) => a.id).toSet();
      final combined = List<GuardianAlertItemModel>.from(current.alerts);
      for (final item in res.alerts) {
        if (item.id.isEmpty || !existingIds.contains(item.id)) {
          combined.add(item);
          if (item.id.isNotEmpty) {
            existingIds.add(item.id);
          }
        }
      }

      if (!ref.mounted) return;
      state = AsyncValue.data(
        GuardianAlertsState(
          alerts: combined,
          nextCursor: res.nextCursor,
          isLoadingMore: false,
          loadMoreError: null,
        ),
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncValue.data(
        current.copyWith(
          isLoadingMore: false,
          loadMoreError: e,
        ),
      );
    }
  }
}

final guardianPatientAlertsProvider = AsyncNotifierProvider.autoDispose
    .family<GuardianPatientAlertsNotifier, GuardianAlertsState, String>(
  (patientId) => GuardianPatientAlertsNotifier(patientId),
  retry: (retryCount, error) => null,
);
