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
}

final todayDosesProvider =
    AsyncNotifierProvider<TodayDosesNotifier, TodayDosesResponseModel>(() {
  return TodayDosesNotifier();
});
