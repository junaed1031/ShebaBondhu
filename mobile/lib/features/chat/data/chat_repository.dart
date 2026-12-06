import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';

class ChatRepository {
  final ApiClient apiClient;

  ChatRepository({required this.apiClient});

  Future<SendMessageResponseModel> sendMessage({
    required String content,
    String? sessionId,
    String? language,
    LocationCoordinates? location,
  }) async {
    try {
      final response = await apiClient.post(
        '/chat/messages',
        data: {
          'session_id': sessionId,
          'content': content,
          'language': ?language,
          if (location != null && location.isValid)
            'location': location.toJson(),
        },
        options: Options(receiveTimeout: const Duration(seconds: 30)),
      );
      return SendMessageResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<ChatSessionListResponseModel> getSessions({
    int limit = 20,
    String? cursor,
  }) async {
    try {
      final response = await apiClient.get(
        '/chat/sessions',
        queryParameters: {
          'limit': limit,
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        },
      );
      return ChatSessionListResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<ChatMessageListResponseModel> getSessionMessages(
    String sessionId, {
    int limit = 50,
    String? cursor,
  }) async {
    try {
      final response = await apiClient.get(
        '/chat/sessions/$sessionId/messages',
        queryParameters: {
          'limit': limit,
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        },
      );
      return ChatMessageListResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  /// Fetches all pages of messages for a session (up to 10 pages = 500 messages)
  /// so the newest messages at the bottom are always visible.
  Future<List<ChatMessageModel>> getAllSessionMessages(String sessionId) async {
    final all = <ChatMessageModel>[];
    final seenIds = <String>{};
    String? cursor;

    for (var page = 0; page < 10; page++) {
      final res = await getSessionMessages(
        sessionId,
        limit: 50,
        cursor: cursor,
      );
      for (final msg in res.messages) {
        if (msg.id.isEmpty || seenIds.add(msg.id)) {
          all.add(msg);
        }
      }
      final next = res.nextCursor;
      if (next == null || next.isEmpty || next == cursor) {
        break;
      }
      cursor = next;
    }

    return all;
  }

  Future<ConfirmActionResponseModel> confirmAction(String actionId) async {
    try {
      final response = await apiClient.post(
        '/chat/actions/$actionId/confirm',
        options: Options(receiveTimeout: const Duration(seconds: 30)),
      );
      return ConfirmActionResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<CancelActionResponseModel> cancelAction(String actionId) async {
    try {
      final response = await apiClient.post(
        '/chat/actions/$actionId/cancel',
        options: Options(receiveTimeout: const Duration(seconds: 30)),
      );
      return CancelActionResponseModel.fromJson(
        response.data as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ChatRepository(apiClient: apiClient);
});
