import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';

class MedicineRepository {
  final ApiClient apiClient;

  MedicineRepository({required this.apiClient});

  Future<List<MedicineModel>> getMedicines({bool activeOnly = true}) async {
    try {
      final response = await apiClient.get(
        '/medicines',
        queryParameters: {'active_only': activeOnly},
      );
      final data = response.data as Map<String, dynamic>;
      final list = data['medicines'] as List<dynamic>? ?? [];
      return list
          .map((item) => MedicineModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<MedicineModel> addMedicine(Map<String, dynamic> data) async {
    try {
      final response = await apiClient.post(
        '/medicines',
        data: data,
      );
      return MedicineModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<MedicineModel> updateMedicine(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      final response = await apiClient.patch(
        '/medicines/$id',
        data: data,
      );
      return MedicineModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<MedicineModel> deactivateMedicine(String id) async {
    try {
      final response = await apiClient.delete('/medicines/$id');
      return MedicineModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<TodayDosesResponseModel> getTodayDoses() async {
    try {
      final response = await apiClient.get('/medicines/doses/today');
      return TodayDosesResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<RecordDoseResponseModel> recordDose(
    String doseLogId, {
    String? takenAt,
  }) async {
    try {
      final response = await apiClient.post(
        '/medicines/doses',
        data: {
          'dose_log_id': doseLogId,
          'taken_at':? takenAt,
        },
      );
      return RecordDoseResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<UndoDoseResponseModel> undoDose(String doseLogId) async {
    try {
      final response = await apiClient.post(
        '/medicines/doses/${Uri.encodeComponent(doseLogId)}/undo',
      );
      return UndoDoseResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<WeeklyAdherenceResponseModel> getAdherence({int days = 7}) async {
    try {
      final response = await apiClient.get(
        '/medicines/adherence',
        queryParameters: {'days': days},
      );
      return WeeklyAdherenceResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final medicineRepositoryProvider = Provider<MedicineRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return MedicineRepository(apiClient: apiClient);
});

