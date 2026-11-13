import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';

class GuardianRepository {
  final ApiClient apiClient;

  GuardianRepository({required this.apiClient});

  /// Generates a new random 8-character invite code (patient only).
  Future<InviteCodeModel> generateInviteCode() async {
    try {
      final response = await apiClient.post('/guardian/invite');
      final data = response.data as Map<String, dynamic>;
      return InviteCodeModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Guardian connects with patient using single-use invite code.
  Future<GuardianLinkResponseModel> connectWithCode(String inviteCode) async {
    try {
      final response = await apiClient.post(
        '/guardian/connect',
        data: {'invite_code': inviteCode.trim().toUpperCase()},
      );
      final data = response.data as Map<String, dynamic>;
      return GuardianLinkResponseModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Patient accepts or declines a pending guardian request.
  Future<GuardianLinkResponseModel> updateLinkStatus({
    required String linkId,
    required String action,
  }) async {
    try {
      final response = await apiClient.patch(
        '/guardian/links/$linkId',
        data: {'action': action.toLowerCase()},
      );
      final data = response.data as Map<String, dynamic>;
      return GuardianLinkResponseModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Revoke guardian link (patient revokes access or guardian disconnects).
  Future<void> revokeLink(String linkId) async {
    try {
      await apiClient.delete('/guardian/links/$linkId');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Patient: lists connected and pending guardians.
  Future<List<GuardianLinkItemModel>> getMyGuardians() async {
    try {
      final response = await apiClient.get('/guardian/my-guardians');
      final data = response.data as Map<String, dynamic>;
      final model = MyGuardiansResponseModel.fromJson(data);
      return model.guardians;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Guardian: lists connected and pending patients.
  Future<List<GuardianLinkItemModel>> getMyPatients() async {
    try {
      final response = await apiClient.get('/guardian/my-patients');
      final data = response.data as Map<String, dynamic>;
      final model = MyPatientsResponseModel.fromJson(data);
      return model.patients;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final guardianRepositoryProvider = Provider<GuardianRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return GuardianRepository(apiClient: apiClient);
});

