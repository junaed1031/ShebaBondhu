import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';

class ReadingRepository {
  final ApiClient apiClient;

  ReadingRepository({required this.apiClient});

  Future<ReadingModel> addReading(Map<String, dynamic> payload) async {
    try {
      final response = await apiClient.post('/readings', data: payload);
      return ReadingModel.fromJson(response.data as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<ReadingListResponseModel> getReadings({
    String? type,
    int days = 7,
  }) async {
    try {
      final response = await apiClient.get(
        '/readings',
        queryParameters: {
          'type': ?type,
          'days': days,
        },
      );
      return ReadingListResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final readingRepositoryProvider = Provider<ReadingRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ReadingRepository(apiClient: apiClient);
});
