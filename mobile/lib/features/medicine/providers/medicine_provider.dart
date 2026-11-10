import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';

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
      ref.read(reminderSchedulerProvider).rescheduleAll(medicines);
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
    _rescheduleFromTodayDoses();
    return doses;
  }

  void _rescheduleFromTodayDoses() {
    try {
      final medicines = ref.read(medicineListProvider).value;
      if (medicines != null) {
        ref.read(reminderSchedulerProvider).rescheduleAll(medicines);
      } else {
        ref
            .read(medicineRepositoryProvider)
            .getMedicines(activeOnly: true)
            .then((meds) {
          ref.read(reminderSchedulerProvider).rescheduleAll(meds);
        }).catchError((_) {});
      }
    } catch (_) {}
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final doses = await ref.read(medicineRepositoryProvider).getTodayDoses();
      _rescheduleFromTodayDoses();
      return doses;
    });
  }

  Future<void> recordDose(String doseLogId, {String? takenAt}) async {
    final processingNotifier = ref.read(processingDosesProvider.notifier);
    if (processingNotifier.isProcessing(doseLogId)) {
      return;
    }

    final previousState = state.value;
    if (previousState == null) return;

    final doseIndex = previousState.doses.indexWhere((d) => d.id == doseLogId);
    if (doseIndex == -1) return;

    final targetDose = previousState.doses[doseIndex];
    if (targetDose.status == 'taken') return;

    processingNotifier.add(doseLogId);

    // 1. Optimistic Update
    final wasMissed = targetDose.status == 'missed';
    final wasPending = targetDose.status == 'pending';
    final nowIso = takenAt ?? DateTime.now().toIso8601String();

    final updatedDose = targetDose.copyWith(
      status: 'taken',
      takenAt: nowIso,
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

      // Reconcile if server returned taken_late or different taken_at
      final currentState = state.value;
      if (currentState != null) {
        final curIndex =
            currentState.doses.indexWhere((d) => d.id == doseLogId);
        if (curIndex != -1) {
          final curDose = currentState.doses[curIndex];
          final reconciledDose = curDose.copyWith(
            status: response.status,
            takenAt: response.takenAt ?? curDose.takenAt,
            takenLate: response.takenLate,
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
    } catch (e) {
      // 4. Rollback on error
      state = AsyncValue.data(previousState);
      rethrow;
    } finally {
      processingNotifier.remove(doseLogId);
    }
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
