import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';

void _debugLogAppointmentError(String operation, Object error) {
  if (error is DioException) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;
    String? code;
    String? message;
    if (data is Map<String, dynamic> && data['error'] is Map<String, dynamic>) {
      final err = data['error'] as Map<String, dynamic>;
      code = err['code']?.toString();
      message = err['message']?.toString();
    }
    message ??= error.message;
    debugPrint(
      '[AppointmentListNotifier.$operation] DioException '
      'status=$statusCode code=$code message=$message',
    );
    return;
  }
  if (error is ApiException) {
    debugPrint(
      '[AppointmentListNotifier.$operation] ApiException '
      'status=${error.statusCode} code=${error.code} message=${error.message}',
    );
    return;
  }
  debugPrint(
    '[AppointmentListNotifier.$operation] Error type=${error.runtimeType}',
  );
}

/// Clock provider for appointment request date bounds (overrideable in tests).
final appointmentClockProvider = Provider<DateTime Function()>((ref) {
  return nowDhakaWallClock;
});

class AppointmentListState {
  final List<AppointmentModel> appointments;
  final String? nextCursor;
  final bool isLoadingMore;
  final Object? loadMoreError;

  const AppointmentListState({
    this.appointments = const [],
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  AppointmentListState copyWith({
    List<AppointmentModel>? appointments,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return AppointmentListState(
      appointments: appointments ?? this.appointments,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class AppointmentListNotifier extends AsyncNotifier<AppointmentListState> {
  static const int pageLimit = 50;

  @override
  FutureOr<AppointmentListState> build() async {
    final repo = ref.watch(appointmentRepositoryProvider);
    try {
      final res = await repo.listAppointments(limit: pageLimit);
      return AppointmentListState(
        appointments: res.appointments,
        nextCursor: res.nextCursor,
      );
    } catch (e) {
      _debugLogAppointmentError('build', e);
      rethrow;
    }
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(appointmentRepositoryProvider);
      try {
        final res = await repo.listAppointments(limit: pageLimit);
        return AppointmentListState(
          appointments: res.appointments,
          nextCursor: res.nextCursor,
        );
      } catch (e) {
        _debugLogAppointmentError('refresh', e);
        rethrow;
      }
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
      final repo = ref.read(appointmentRepositoryProvider);
      final res = await repo.listAppointments(
        limit: pageLimit,
        cursor: current.nextCursor,
      );
      if (!ref.mounted) return;

      final existingIds = current.appointments.map((a) => a.id).toSet();
      final combined = List<AppointmentModel>.from(current.appointments);
      for (final item in res.appointments) {
        if (item.id.isEmpty || existingIds.add(item.id)) {
          combined.add(item);
        }
      }

      state = AsyncValue.data(
        AppointmentListState(
          appointments: combined,
          nextCursor: res.nextCursor,
          isLoadingMore: false,
          loadMoreError: null,
        ),
      );
    } catch (e) {
      _debugLogAppointmentError('loadMore', e);
      if (!ref.mounted) return;
      state = AsyncValue.data(
        current.copyWith(
          isLoadingMore: false,
          loadMoreError: e,
        ),
      );
    }
  }

  void upsertAppointment(AppointmentModel updated) {
    final current = state.value;
    if (current == null) return;
    final idx = current.appointments.indexWhere((a) => a.id == updated.id);
    final nextList = List<AppointmentModel>.from(current.appointments);
    if (idx >= 0) {
      nextList[idx] = updated;
    } else {
      nextList.insert(0, updated);
    }
    state = AsyncValue.data(current.copyWith(appointments: nextList));
  }
}

final appointmentListProvider = AsyncNotifierProvider.autoDispose<
    AppointmentListNotifier, AppointmentListState>(
  () => AppointmentListNotifier(),
  retry: (retryCount, error) => null,
);

final appointmentDetailProvider =
    FutureProvider.autoDispose.family<AppointmentModel, String>(
  (ref, appointmentId) async {
    final repo = ref.watch(appointmentRepositoryProvider);
    return repo.getAppointment(appointmentId);
  },
  retry: (retryCount, error) => null,
);
