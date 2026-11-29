import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

class GuardianDashboardRepository {
  final ApiClient apiClient;

  GuardianDashboardRepository({required this.apiClient});

  /// Fetches today's medicine status, doses, latest readings, weekly adherence,
  /// and WhatsApp URL for a linked patient.
  Future<GuardianPatientStatusModel> getPatientStatus(String patientId) async {
    try {
      final response = await apiClient.get(
        '/guardian/patients/$patientId/status',
      );
      final data = response.data as Map<String, dynamic>;
      return GuardianPatientStatusModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Fetches readings and trend for a linked patient.
  Future<ReadingListResponseModel> getPatientReadings({
    required String patientId,
    required String type,
    int days = 7,
  }) async {
    try {
      final response = await apiClient.get(
        '/guardian/patients/$patientId/readings',
        queryParameters: {
          'type': type,
          'days': days,
        },
      );
      final data = response.data as Map<String, dynamic>;
      return ReadingListResponseModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Fetches paginated alert history for a linked patient.
  Future<GuardianAlertsResponseModel> getPatientAlerts({
    required String patientId,
    int limit = 20,
    String? cursor,
  }) async {
    try {
      final response = await apiClient.get(
        '/guardian/alerts',
        queryParameters: {
          'patient_id': patientId,
          'limit': limit,
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        },
      );
      final data = response.data as Map<String, dynamic>;
      return GuardianAlertsResponseModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final guardianDashboardRepositoryProvider =
    Provider<GuardianDashboardRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return GuardianDashboardRepository(apiClient: apiClient);
});
