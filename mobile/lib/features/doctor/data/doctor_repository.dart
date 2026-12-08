import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';

class DoctorRepository {
  final ApiClient apiClient;

  DoctorRepository({required this.apiClient});

  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    final queryParams = <String, dynamic>{
      'limit': limit,
    };
    if (specialty != null && specialty.trim().isNotEmpty) {
      queryParams['specialty'] = specialty.trim();
    }
    if (city != null && city.trim().isNotEmpty) {
      queryParams['city'] = city.trim();
    }
    if (area != null && area.trim().isNotEmpty) {
      queryParams['area'] = area.trim();
    }
    if (name != null && name.trim().isNotEmpty) {
      queryParams['name'] = name.trim();
    }
    if (cursor != null && cursor.trim().isNotEmpty) {
      queryParams['cursor'] = cursor.trim();
    }

    final response = await apiClient.get(
      '/doctors/search',
      queryParameters: queryParams,
    );
    return DoctorSearchResponseModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }

  Future<PublicDoctorModel> getDoctorProfile(String doctorId) async {
    final response = await apiClient.get('/doctors/${doctorId.trim()}');
    return PublicDoctorModel.fromJson(
      response.data as Map<String, dynamic>,
    );
  }
}

final doctorRepositoryProvider = Provider<DoctorRepository>((ref) {
  return DoctorRepository(apiClient: ref.watch(apiClientProvider));
});
