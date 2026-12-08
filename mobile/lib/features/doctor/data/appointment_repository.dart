import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';

class AppointmentRepository {
  final ApiClient apiClient;

  AppointmentRepository({required this.apiClient});

  Future<AppointmentModel> createAppointment(
    AppointmentCreatePayload payload,
  ) async {
    final response = await apiClient.post(
      '/appointments',
      data: payload.toJson(),
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentListResponseModel> listAppointments({
    String? status,
    int limit = 50,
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
      '/appointments',
      queryParameters: queryParams,
    );
    return AppointmentListResponseModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> getAppointment(String appointmentId) async {
    final response = await apiClient.get(
      '/appointments/${appointmentId.trim()}',
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> updateSummaryPermission(
    String appointmentId, {
    required bool allowSummary,
  }) async {
    final response = await apiClient.patch(
      '/appointments/${appointmentId.trim()}/summary-permission',
      data: <String, dynamic>{'allow_summary': allowSummary},
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> cancelAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    final trimmedReason = reason?.trim();
    final response = await apiClient.post(
      '/appointments/${appointmentId.trim()}/cancel',
      data: (trimmedReason != null && trimmedReason.isNotEmpty)
          ? <String, dynamic>{'reason': trimmedReason}
          : <String, dynamic>{},
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> confirmAppointment(
    String appointmentId, {
    String? scheduledAt,
  }) async {
    final trimmedScheduledAt = scheduledAt?.trim();
    final response = await apiClient.post(
      '/appointments/${appointmentId.trim()}/confirm',
      data: (trimmedScheduledAt != null && trimmedScheduledAt.isNotEmpty)
          ? <String, dynamic>{'scheduled_at': trimmedScheduledAt}
          : <String, dynamic>{},
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> rejectAppointment(
    String appointmentId, {
    String? reason,
  }) async {
    final trimmedReason = reason?.trim();
    final response = await apiClient.post(
      '/appointments/${appointmentId.trim()}/reject',
      data: (trimmedReason != null && trimmedReason.isNotEmpty)
          ? <String, dynamic>{'reason': trimmedReason}
          : <String, dynamic>{},
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<AppointmentModel> completeAppointment(String appointmentId) async {
    final response = await apiClient.post(
      '/appointments/${appointmentId.trim()}/complete',
      data: <String, dynamic>{},
    );
    return AppointmentModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }
}

final appointmentRepositoryProvider = Provider<AppointmentRepository>((ref) {
  return AppointmentRepository(apiClient: ref.watch(apiClientProvider));
});
