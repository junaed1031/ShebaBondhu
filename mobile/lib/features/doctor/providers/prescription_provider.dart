import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';

class PrescriptionListState {
  final List<PrescriptionModel> prescriptions;
  final String? nextCursor;
  final bool isLoadingMore;
  final Object? loadMoreError;

  const PrescriptionListState({
    this.prescriptions = const [],
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  PrescriptionListState copyWith({
    List<PrescriptionModel>? prescriptions,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return PrescriptionListState(
      prescriptions: prescriptions ?? this.prescriptions,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class PrescriptionListNotifier extends AsyncNotifier<PrescriptionListState> {
  static const int pageLimit = 20;

  @override
  FutureOr<PrescriptionListState> build() async {
    final repo = ref.watch(prescriptionRepositoryProvider);
    final res = await repo.listPrescriptions(limit: pageLimit);
    return PrescriptionListState(
      prescriptions: res.prescriptions,
      nextCursor: res.nextCursor,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(prescriptionRepositoryProvider);
      final res = await repo.listPrescriptions(limit: pageLimit);
      return PrescriptionListState(
        prescriptions: res.prescriptions,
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
      final repo = ref.read(prescriptionRepositoryProvider);
      final res = await repo.listPrescriptions(
        limit: pageLimit,
        cursor: current.nextCursor,
      );
      if (!ref.mounted) return;

      final existingIds = current.prescriptions.map((p) => p.id).toSet();
      final combined = List<PrescriptionModel>.from(current.prescriptions);
      for (final item in res.prescriptions) {
        if (item.id.isEmpty || existingIds.add(item.id)) {
          combined.add(item);
        }
      }

      state = AsyncValue.data(
        PrescriptionListState(
          prescriptions: combined,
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

final prescriptionListProvider = AsyncNotifierProvider.autoDispose<
    PrescriptionListNotifier, PrescriptionListState>(
  () => PrescriptionListNotifier(),
  retry: (retryCount, error) => null,
);

final prescriptionDetailProvider =
    FutureProvider.autoDispose.family<PrescriptionModel, String>(
  (ref, prescriptionId) async {
    final repo = ref.watch(prescriptionRepositoryProvider);
    return repo.getPrescription(prescriptionId);
  },
  retry: (retryCount, error) => null,
);
