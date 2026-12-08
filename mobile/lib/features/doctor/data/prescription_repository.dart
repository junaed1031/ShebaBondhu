import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';

class PrescriptionRepository {
  final ApiClient apiClient;

  PrescriptionRepository({required this.apiClient});

  Future<PrescriptionListResponseModel> listPrescriptions({
    String? status,
    int limit = 20,
    String? cursor,
  }) async {
    final queryParams = <String, dynamic>{
      'limit': limit,
    };
    if (status != null && status.trim().isNotEmpty) {
      queryParams['status'] = status.trim();
    }
    if (cursor != null && cursor.trim().isNotEmpty) {
      queryParams['cursor'] = cursor.trim();
    }

    final response = await apiClient.get(
      '/prescriptions',
      queryParameters: queryParams,
    );
    return PrescriptionListResponseModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PrescriptionModel> getPrescription(String prescriptionId) async {
    final response = await apiClient.get(
      '/prescriptions/${prescriptionId.trim()}',
    );
    return PrescriptionModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PrescriptionConfirmResultModel> confirmPrescription(
    String prescriptionId, {
    List<String>? selectedItemIds,
  }) async {
    final response = await apiClient.post(
      '/prescriptions/${prescriptionId.trim()}/confirm',
      data: selectedItemIds != null
          ? <String, dynamic>{'selected_item_ids': selectedItemIds}
          : <String, dynamic>{},
    );
    return PrescriptionConfirmResultModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PrescriptionDeclineResultModel> declinePrescription(
    String prescriptionId,
  ) async {
    final response = await apiClient.post(
      '/prescriptions/${prescriptionId.trim()}/decline',
      data: <String, dynamic>{},
    );
    return PrescriptionDeclineResultModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PrescriptionModel> createPrescription(
    String appointmentId,
    PrescriptionCreatePayload payload,
  ) async {
    final response = await apiClient.post(
      '/appointments/${appointmentId.trim()}/prescriptions',
      data: payload.toJson(),
    );
    return PrescriptionModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }
}

final prescriptionRepositoryProvider = Provider<PrescriptionRepository>((ref) {
  return PrescriptionRepository(apiClient: ref.watch(apiClientProvider));
});
