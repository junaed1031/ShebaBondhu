import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';

/// Clock provider for dose availability & time picker bounds (overrideable in tests).
final doseClockProvider = Provider<DateTime Function()>((ref) {
  return nowDhakaWallClock;
});

/// Holds a pending dose_log_id whose Taken sheet should open when MedicineListScreen mounts.
class PendingTakenSheetDoseIdNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setPending(String? doseLogId) {
    state = doseLogId;
  }

  void clear() {
    state = null;
  }
}

final pendingTakenSheetDoseIdProvider =
    NotifierProvider<PendingTakenSheetDoseIdNotifier, String?>(() {
  return PendingTakenSheetDoseIdNotifier();
});

class MedicineListNotifier extends AsyncNotifier<List<MedicineModel>> {
  @override
  FutureOr<List<MedicineModel>> build() async {
    final list = await ref
        .watch(medicineRepositoryProvider)
        .getMedicines(activeOnly: true);
    _rescheduleReminders(list);
    return list;
  }

  void _rescheduleReminders(List<MedicineModel> medicines) {
    try {
      final todayDoses = ref.read(todayDosesProvider).value?.doses;
      final languageCode = ref.read(sessionProvider).userProfile?.language;
      ref.read(reminderSchedulerProvider).rescheduleAll(
            medicines,
            todayDoses: todayDoses,
            languageCode: languageCode,
          );
    } catch (_) {}
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final list = await ref
          .read(medicineRepositoryProvider)
          .getMedicines(activeOnly: true);
      _rescheduleReminders(list);
      return list;
    });
  }

  Future<MedicineModel> addMedicine(Map<String, dynamic> data) async {
    final repo = ref.read(medicineRepositoryProvider);
    final created = await repo.addMedicine(data);
    ref.invalidateSelf();
    ref.invalidate(todayDosesProvider);
    return created;
  }

  Future<MedicineModel> updateMedicine(
    String id,
    Map<String, dynamic> data,
  ) async {
    final repo = ref.read(medicineRepositoryProvider);
    final updated = await repo.updateMedicine(id, data);
    ref.invalidateSelf();
    ref.invalidate(todayDosesProvider);
    return updated;
  }

  Future<MedicineModel> deactivateMedicine(String id) async {
    final repo = ref.read(medicineRepositoryProvider);
    final deactivated = await repo.deactivateMedicine(id);
    ref.invalidateSelf();
    ref.invalidate(todayDosesProvider);
    return deactivated;
  }
}

final medicineListProvider =
    AsyncNotifierProvider<MedicineListNotifier, List<MedicineModel>>(() {
  return MedicineListNotifier();
});

class ProcessingDosesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => <String>{};

  bool isProcessing(String doseId) => state.contains(doseId);

  void add(String doseId) {
    state = {...state, doseId};
  }

  void remove(String doseId) {
    state = state.where((id) => id != doseId).toSet();
  }
}

final processingDosesProvider =
    NotifierProvider<ProcessingDosesNotifier, Set<String>>(() {
  return ProcessingDosesNotifier();
});

class TodayDosesNotifier extends AsyncNotifier<TodayDosesResponseModel> {
  @override
  FutureOr<TodayDosesResponseModel> build() async {
    final doses = await ref.watch(medicineRepositoryProvider).getTodayDoses();
    _rescheduleFromTodayDoses(doses.doses);
    return doses;
  }

  void _rescheduleFromTodayDoses(List<DoseLogModel> todayDoses) {
    try {
      final languageCode = ref.read(sessionProvider).userProfile?.language;
      final medicines = ref.read(medicineListProvider).value;
      if (medicines != null) {
        ref.read(reminderSchedulerProvider).rescheduleAll(
              medicines,
              todayDoses: todayDoses,
              languageCode: languageCode,
            );
      } else {
        ref
            .read(medicineRepositoryProvider)
            .getMedicines(activeOnly: true)
            .then((meds) {
          ref.read(reminderSchedulerProvider).rescheduleAll(
                meds,
                todayDoses: todayDoses,
                languageCode: languageCode,
              );
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final doses = await ref.read(medicineRepositoryProvider).getTodayDoses();
      _rescheduleFromTodayDoses(doses.doses);
      return doses;
    });
  }

  Future<RecordDoseResponseModel?> recordDose(
    String doseLogId, {
    String? takenAt,
  }) async {
    final processingNotifier = ref.read(processingDosesProvider.notifier);
    if (processingNotifier.isProcessing(doseLogId)) {
      return null;
    }

    final previousState = state.value;
    if (previousState == null) return null;

    final doseIndex = previousState.doses.indexWhere((d) => d.id == doseLogId);
    if (doseIndex == -1) return null;

    final targetDose = previousState.doses[doseIndex];
    if (targetDose.status == 'taken') return null;

    processingNotifier.add(doseLogId);

    // 1. Optimistic Update
    final wasMissed = targetDose.status == 'missed';
    final wasPending = targetDose.status == 'pending';
    final nowIso = takenAt ?? formatDoseIsoTimestamp(ref.read(doseClockProvider)());

    final updatedDose = targetDose.copyWith(
      status: 'taken',
      takenAt: nowIso,
      isLate: wasMissed || targetDose.isLate,
      takenLate: wasMissed || targetDose.takenLate,
    );

    final updatedDoses = List<DoseLogModel>.from(previousState.doses);
    updatedDoses[doseIndex] = updatedDose;

    final prevSummary = previousState.summary;
    final newTaken = prevSummary.taken + 1;
    final newMissed = wasMissed
        ? (prevSummary.missed > 0 ? prevSummary.missed - 1 : 0)
        : prevSummary.missed;
    final newPending = wasPending
        ? (prevSummary.pending > 0 ? prevSummary.pending - 1 : 0)
        : prevSummary.pending;
    final due = prevSummary.due;
    final adherencePct = due > 0 ? ((newTaken / due) * 100).round() : 100;
    final adherenceStatus = adherencePct >= 80
        ? 'green'
        : (adherencePct >= 50 ? 'yellow' : 'red');

    final updatedSummary = prevSummary.copyWith(
      taken: newTaken,
      missed: newMissed,
      pending: newPending,
      adherencePct: adherencePct,
      adherenceStatus: adherenceStatus,
    );

    // Apply optimistic update immediately
    state = AsyncValue.data(
      previousState.copyWith(
        doses: updatedDoses,
        summary: updatedSummary,
      ),
    );

    // 2. Cancel pending local notification for that dose
    try {
      ref.read(reminderSchedulerProvider).cancelReminderForDose(targetDose);
    } catch (_) {}

    // 3. Perform network call
    try {
      final repo = ref.read(medicineRepositoryProvider);
      final response = await repo.recordDose(doseLogId, takenAt: takenAt);

      // Reconcile server-computed fields
      final currentState = state.value;
      if (currentState != null) {
        final curIndex =
            currentState.doses.indexWhere((d) => d.id == doseLogId);
        if (curIndex != -1) {
          final curDose = currentState.doses[curIndex];
          final reconciledDose = curDose.copyWith(
            status: response.status,
            takenAt: response.takenAt ?? curDose.takenAt,
            recordedAt: response.recordedAt ?? curDose.recordedAt,
            isLate: response.isLate,
            takenLate: response.takenLate,
            recordedAfterAlert: response.recordedAfterAlert,
            canUndo: response.canUndo,
          );
          final reconciledList = List<DoseLogModel>.from(currentState.doses);
          reconciledList[curIndex] = reconciledDose;
          state = AsyncValue.data(
            currentState.copyWith(doses: reconciledList),
          );
        }
      }

      // Invalidate weekly adherence since adherence summary changed
      ref.invalidate(weeklyAdherenceProvider);
      return response;
    } catch (e) {
      // 4. Rollback on error and restore local reminder if applicable
      state = AsyncValue.data(previousState);
      _restoreDoseReminderSafe(targetDose);
      rethrow;
    } finally {
      processingNotifier.remove(doseLogId);
    }
  }

  Future<UndoDoseResponseModel?> undoDose(String doseLogId) async {
    final processingNotifier = ref.read(processingDosesProvider.notifier);
    if (processingNotifier.isProcessing(doseLogId)) {
      return null;
    }

    final previousState = state.value;
    if (previousState == null) return null;

    final doseIndex = previousState.doses.indexWhere((d) => d.id == doseLogId);
    if (doseIndex == -1) return null;

    final targetDose = previousState.doses[doseIndex];
    if (targetDose.status != 'taken') return null;

    processingNotifier.add(doseLogId);

    // 1. Optimistic revert to pending
    final wasLate = targetDose.isLate || targetDose.takenLate;
    final revertedDose = targetDose.copyWith(
      status: 'pending',
      clearTakenAt: true,
      clearRecordedAt: true,
      isLate: false,
      takenLate: false,
      recordedAfterAlert: false,
      canUndo: false,
    );

    final updatedDoses = List<DoseLogModel>.from(previousState.doses);
    updatedDoses[doseIndex] = revertedDose;

    final prevSummary = previousState.summary;
    final newTaken = prevSummary.taken > 0 ? prevSummary.taken - 1 : 0;
    final newPending = prevSummary.pending + 1;
    final newLateCount = wasLate && prevSummary.lateCount > 0
        ? prevSummary.lateCount - 1
        : prevSummary.lateCount;
    final due = prevSummary.due;
    final adherencePct = due > 0 ? ((newTaken / due) * 100).round() : 100;
    final adherenceStatus = adherencePct >= 80
        ? 'green'
        : (adherencePct >= 50 ? 'yellow' : 'red');

    final updatedSummary = prevSummary.copyWith(
      taken: newTaken,
      pending: newPending,
      lateCount: newLateCount,
      adherencePct: adherencePct,
      adherenceStatus: adherenceStatus,
    );

    state = AsyncValue.data(
      previousState.copyWith(
        doses: updatedDoses,
        summary: updatedSummary,
      ),
    );

    try {
      final repo = ref.read(medicineRepositoryProvider);
      final response = await repo.undoDose(doseLogId);

      final currentState = state.value;
      if (currentState != null) {
        final curIndex =
            currentState.doses.indexWhere((d) => d.id == doseLogId);
        if (curIndex != -1) {
          final curDose = currentState.doses[curIndex];
          final reconciledDose = curDose.copyWith(
            status: response.status,
            clearTakenAt: response.takenAt == null,
            takenAt: response.takenAt,
            clearRecordedAt: response.recordedAt == null,
            recordedAt: response.recordedAt,
            isLate: response.isLate,
            takenLate: response.takenLate,
            recordedAfterAlert: response.recordedAfterAlert,
            canUndo: response.canUndo,
          );
          final reconciledList = List<DoseLogModel>.from(currentState.doses);
          reconciledList[curIndex] = reconciledDose;
          state = AsyncValue.data(
            currentState.copyWith(doses: reconciledList),
          );
        }
      }

      // Restore local reminder if scheduled time is still in the future
      _restoreDoseReminderSafe(revertedDose);

      ref.invalidate(weeklyAdherenceProvider);
      return response;
    } catch (e) {
      state = AsyncValue.data(previousState);
      rethrow;
    } finally {
      processingNotifier.remove(doseLogId);
    }
  }

  void _restoreDoseReminderSafe(DoseLogModel dose) {
    try {
      final medicines = ref.read(medicineListProvider).value;
      final languageCode = ref.read(sessionProvider).userProfile?.language;
      ref.read(reminderSchedulerProvider).restoreReminderForDose(
            dose,
            medicines: medicines,
            languageCode: languageCode,
            referenceNow: ref.read(doseClockProvider)(),
          );
    } catch (_) {}
  }
}

final todayDosesProvider =
    AsyncNotifierProvider<TodayDosesNotifier, TodayDosesResponseModel>(() {
  return TodayDosesNotifier();
});

class WeeklyAdherenceNotifier
    extends AsyncNotifier<WeeklyAdherenceResponseModel> {
  @override
  FutureOr<WeeklyAdherenceResponseModel> build() async {
    return ref.watch(medicineRepositoryProvider).getAdherence(days: 7);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      return ref.read(medicineRepositoryProvider).getAdherence(days: 7);
    });
  }
}

final weeklyAdherenceProvider = AsyncNotifierProvider<
    WeeklyAdherenceNotifier, WeeklyAdherenceResponseModel>(() {
  return WeeklyAdherenceNotifier();
});
