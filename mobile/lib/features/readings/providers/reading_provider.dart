import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_repository.dart';

/// Remembers the last used blood sugar unit ('mg/dL' or 'mmol/L').
class LastSugarUnitNotifier extends Notifier<String> {
  bool _userExplicitlySet = false;

  @override
  String build() => 'mg/dL';

  void setUnit(String unit) {
    if (unit == 'mg/dL' || unit == 'mmol/L') {
      _userExplicitlySet = true;
      state = unit;
    }
  }

  void seedFromLatestReadingIfUnset(String? unit) {
    if (!_userExplicitlySet && (unit == 'mg/dL' || unit == 'mmol/L')) {
      state = unit!;
    }
  }
}

final lastSugarUnitProvider = NotifierProvider<LastSugarUnitNotifier, String>(
  () => LastSugarUnitNotifier(),
);

class ReadingFilterState {
  final String type; // 'sugar' | 'bp'
  final int days; // 7 | 30

  const ReadingFilterState({
    this.type = 'sugar',
    this.days = 7,
  });

  ReadingFilterState copyWith({
    String? type,
    int? days,
  }) {
    return ReadingFilterState(
      type: type ?? this.type,
      days: days ?? this.days,
    );
  }
}

class ReadingFilterNotifier extends Notifier<ReadingFilterState> {
  @override
  ReadingFilterState build() => const ReadingFilterState();

  void setType(String type) {
    if ((type == 'sugar' || type == 'bp') && state.type != type) {
      state = state.copyWith(type: type);
    }
  }

  void setDays(int days) {
    if ((days == 7 || days == 30) && state.days != days) {
      state = state.copyWith(days: days);
    }
  }
}

final readingFilterProvider =
    NotifierProvider<ReadingFilterNotifier, ReadingFilterState>(
  () => ReadingFilterNotifier(),
);

class ReadingHistoryNotifier extends AsyncNotifier<ReadingListResponseModel> {
  @override
  FutureOr<ReadingListResponseModel> build() async {
    final filter = ref.watch(readingFilterProvider);
    final repo = ref.watch(readingRepositoryProvider);
    final res = await repo.getReadings(type: filter.type, days: filter.days);
    if (ref.mounted && filter.type == 'sugar' && res.readings.isNotEmpty) {
      ref
          .read(lastSugarUnitProvider.notifier)
          .seedFromLatestReadingIfUnset(res.readings.first.unit);
    }
    return res;
  }

  Future<void> refresh() async {
    final filter = ref.read(readingFilterProvider);
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final res = await ref
          .read(readingRepositoryProvider)
          .getReadings(type: filter.type, days: filter.days);
      if (ref.mounted && filter.type == 'sugar' && res.readings.isNotEmpty) {
        ref
            .read(lastSugarUnitProvider.notifier)
            .seedFromLatestReadingIfUnset(res.readings.first.unit);
      }
      return res;
    });
  }
}

final readingHistoryProvider =
    AsyncNotifierProvider<ReadingHistoryNotifier, ReadingListResponseModel>(
  () => ReadingHistoryNotifier(),
  retry: (retryCount, error) => null,
);

class HealthSnapshotNotifier extends AsyncNotifier<HealthSnapshotData> {
  @override
  FutureOr<HealthSnapshotData> build() async {
    return _fetchSnapshot(ref.watch(readingRepositoryProvider));
  }

  Future<HealthSnapshotData> _fetchSnapshot(ReadingRepository repo) async {
    final results = await Future.wait([
      repo.getReadings(type: 'sugar', days: 30),
      repo.getReadings(type: 'bp', days: 30),
    ]);

    final sugarRes = results[0];
    final bpRes = results[1];
    final latestSugar =
        sugarRes.readings.isNotEmpty ? sugarRes.readings.first : null;
    final latestBp = bpRes.readings.isNotEmpty ? bpRes.readings.first : null;

    if (ref.mounted && latestSugar != null) {
      ref
          .read(lastSugarUnitProvider.notifier)
          .seedFromLatestReadingIfUnset(latestSugar.unit);
    }

    return HealthSnapshotData(
      latestSugar: latestSugar,
      sugarTrend: sugarRes.trend,
      latestBp: latestBp,
      bpTrend: bpRes.trend,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => _fetchSnapshot(ref.read(readingRepositoryProvider)),
    );
  }

  Future<ReadingModel> submitReading(Map<String, dynamic> payload) async {
    final repo = ref.read(readingRepositoryProvider);
    final created = await repo.addReading(payload);
    if (ref.mounted &&
        payload['type'] == 'sugar' &&
        payload['unit'] is String) {
      ref
          .read(lastSugarUnitProvider.notifier)
          .setUnit(payload['unit'] as String);
    }
    if (ref.mounted) {
      ref.invalidateSelf();
      ref.invalidate(readingHistoryProvider);
    }
    return created;
  }
}

final healthSnapshotProvider =
    AsyncNotifierProvider<HealthSnapshotNotifier, HealthSnapshotData>(
  () => HealthSnapshotNotifier(),
  retry: (retryCount, error) => null,
);
