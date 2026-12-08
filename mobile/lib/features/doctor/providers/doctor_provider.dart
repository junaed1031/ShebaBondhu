import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';

class DoctorSearchState {
  final DoctorSearchFilters filters;
  final List<PublicDoctorModel> doctors;
  final String? nextCursor;
  final bool isLoadingMore;
  final Object? loadMoreError;

  const DoctorSearchState({
    this.filters = const DoctorSearchFilters(),
    this.doctors = const [],
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  DoctorSearchState copyWith({
    DoctorSearchFilters? filters,
    List<PublicDoctorModel>? doctors,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return DoctorSearchState(
      filters: filters ?? this.filters,
      doctors: doctors ?? this.doctors,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class DoctorSearchNotifier extends AsyncNotifier<DoctorSearchState> {
  static const int pageLimit = 20;

  final bool readOnly;
  DoctorSearchFilters _filters = const DoctorSearchFilters();

  DoctorSearchNotifier(this.readOnly);

  @override
  FutureOr<DoctorSearchState> build() async {
    final repo = ref.watch(doctorRepositoryProvider);
    return _fetchFirstPage(repo, _filters);
  }

  Future<DoctorSearchState> _fetchFirstPage(
    DoctorRepository repo,
    DoctorSearchFilters filters,
  ) async {
    final res = await repo.searchDoctors(
      specialty: filters.specialty,
      city: filters.city,
      area: filters.area,
      name: filters.name,
      limit: pageLimit,
    );
    return DoctorSearchState(
      filters: filters,
      doctors: res.doctors,
      nextCursor: res.nextCursor,
    );
  }

  Future<void> applyFilters(DoctorSearchFilters nextFilters) async {
    _filters = nextFilters;
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(doctorRepositoryProvider);
      return _fetchFirstPage(repo, nextFilters);
    });
  }

  Future<void> clearFilters() async {
    await applyFilters(const DoctorSearchFilters());
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(doctorRepositoryProvider);
      return _fetchFirstPage(repo, _filters);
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
      final repo = ref.read(doctorRepositoryProvider);
      final res = await repo.searchDoctors(
        specialty: current.filters.specialty,
        city: current.filters.city,
        area: current.filters.area,
        name: current.filters.name,
        limit: pageLimit,
        cursor: current.nextCursor,
      );
      if (!ref.mounted) return;

      final existingIds = current.doctors.map((d) => d.id).toSet();
      final combined = List<PublicDoctorModel>.from(current.doctors);
      for (final doctor in res.doctors) {
        if (doctor.id.isEmpty || existingIds.add(doctor.id)) {
          combined.add(doctor);
        }
      }

      state = AsyncValue.data(
        DoctorSearchState(
          filters: current.filters,
          doctors: combined,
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

final doctorSearchProvider = AsyncNotifierProvider.autoDispose
    .family<DoctorSearchNotifier, DoctorSearchState, bool>(
  (readOnly) => DoctorSearchNotifier(readOnly),
  retry: (retryCount, error) => null,
);

final doctorProfileProvider =
    FutureProvider.autoDispose.family<PublicDoctorModel, String>(
  (ref, doctorId) async {
    final repo = ref.watch(doctorRepositoryProvider);
    return repo.getDoctorProfile(doctorId);
  },
  retry: (retryCount, error) => null,
);
