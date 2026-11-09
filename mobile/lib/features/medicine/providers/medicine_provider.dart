import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';

class MedicineListNotifier extends AsyncNotifier<List<MedicineModel>> {
  @override
  FutureOr<List<MedicineModel>> build() {
    return ref.watch(medicineRepositoryProvider).getMedicines(activeOnly: true);
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      return ref.read(medicineRepositoryProvider).getMedicines(activeOnly: true);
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
  FutureOr<TodayDosesResponseModel> build() {
    return ref.watch(medicineRepositoryProvider).getTodayDoses();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      return ref.read(medicineRepositoryProvider).getTodayDoses();
    });
  }
}

final todayDosesProvider =
    AsyncNotifierProvider<TodayDosesNotifier, TodayDosesResponseModel>(() {
  return TodayDosesNotifier();
});

