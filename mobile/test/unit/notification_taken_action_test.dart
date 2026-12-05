import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';

class _FakeActionPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final List<int> cancelledIds = [];
  DidReceiveNotificationResponseCallback? registeredForegroundCallback;
  DidReceiveBackgroundNotificationResponseCallback?
      registeredBackgroundCallback;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    registeredForegroundCallback = onDidReceiveNotificationResponse;
    registeredBackgroundCallback = onDidReceiveBackgroundNotificationResponse;
    return true;
  }

  @override
  Future<void> cancel({required int id, String? tag}) async {
    cancelledIds.add(id);
  }
}

class _RecordedRequest {
  final String method;
  final String path;
  final Map<String, dynamic> headers;
  final Map<String, dynamic>? body;

  const _RecordedRequest({
    required this.method,
    required this.path,
    required this.headers,
    required this.body,
  });
}

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) responder;
  final List<_RecordedRequest> requests = [];

  _MockAdapter(this.responder);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Map<String, dynamic>? body;
    if (options.data is Map<String, dynamic>) {
      body = Map<String, dynamic>.from(options.data as Map<String, dynamic>);
    } else if (options.data is Map) {
      body = Map<String, dynamic>.from(options.data as Map);
    }
    requests.add(
      _RecordedRequest(
        method: options.method,
        path: options.path,
        headers: Map<String, dynamic>.from(options.headers),
        body: body,
      ),
    );
    return responder(options);
  }
}

Dio _buildMockDio(_MockAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8000'));
  dio.httpClientAdapter = adapter;
  return dio;
}

void main() {
  group('Background Taken Notification Action Tests', () {
    test('local reminder JSON payload succeeds: initializes Firebase, gets fresh token, POSTs /medicines/doses, and cancels primary + follow-up', () async {
      var firebaseInitCalled = false;
      var tokenRequested = false;
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'id': '20261109_0800_med-1',
            'status': 'taken',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final dio = _buildMockDio(adapter);

      final primaryId = generateNotificationId(
        'med-1',
        '08:00',
        DateTime(2026, 11, 9),
      );
      final followupId = generateFollowupNotificationId(
        'med-1',
        '08:00',
        DateTime(2026, 11, 9),
      );

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: primaryId,
        actionId: NotificationService.takenActionId,
        payload: jsonEncode({
          'type': 'medicine_reminder',
          'medicine_id': 'med-1',
          'dose_log_id': '20261109_0800_med-1',
          'primary_notification_id': primaryId,
          'followup_notification_id': followupId,
          'route': '/medicines',
        }),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {
          firebaseInitCalled = true;
        },
        getFreshIdToken: () async {
          tokenRequested = true;
          return 'fresh-id-token-123';
        },
        dio: dio,
        plugin: plugin,
        nowProvider: () => DateTime(2026, 11, 9, 8, 2),
      );

      expect(result, isTrue);
      expect(firebaseInitCalled, isTrue);
      expect(tokenRequested, isTrue);
      expect(adapter.requests.length, equals(1));

      final req = adapter.requests.first;
      expect(req.method, equals('POST'));
      expect(req.path, equals('/medicines/doses'));
      expect(req.headers['Authorization'], equals('Bearer fresh-id-token-123'));
      expect(req.body?['dose_log_id'], equals('20261109_0800_med-1'));
      expect(req.body?['taken_at'], equals('2026-11-09T08:02:00+06:00'));

      expect(plugin.cancelledIds, containsAll(<int>[primaryId, followupId]));
      expect(plugin.cancelledIds.length, equals(2));
    });

    test('dose_prealert URI payload succeeds and cancels pre-alert plus derived primary & follow-up IDs', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({'id': '20261109_0800_med-1', 'status': 'taken'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final dio = _buildMockDio(adapter);

      const prealertId = 123456;
      final primaryId = generateNotificationId(
        'med-1',
        '08:00',
        DateTime(2026, 11, 9),
      );
      final followupId = generateFollowupNotificationId(
        'med-1',
        '08:00',
        DateTime(2026, 11, 9),
      );

      const response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: prealertId,
        actionId: NotificationService.takenActionId,
        payload: '/medicines?openTakenDoseId=20261109_0800_med-1',
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => 'fresh-token',
        dio: dio,
        plugin: plugin,
        nowProvider: () => DateTime(2026, 11, 9, 8, 22),
      );

      expect(result, isTrue);
      expect(adapter.requests.length, equals(1));
      expect(
        adapter.requests.first.body?['dose_log_id'],
        equals('20261109_0800_med-1'),
      );
      expect(
        plugin.cancelledIds,
        containsAll(<int>[prealertId, primaryId, followupId]),
      );
    });

    test('no signed-in user: leaves notification and skips HTTP call', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        throw StateError('Should not make network request when no user');
      });
      final dio = _buildMockDio(adapter);

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 55,
        actionId: NotificationService.takenActionId,
        payload: jsonEncode({'dose_log_id': '20261109_0800_med-1'}),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => null,
        dio: dio,
        plugin: plugin,
      );

      expect(result, isFalse);
      expect(adapter.requests, isEmpty);
      expect(plugin.cancelledIds, isEmpty);
    });

    test('backend 422 TOO_EARLY (DOSE_EARLY_WINDOW): leaves notification uncancelled', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {
              'code': 'TOO_EARLY',
              'message': 'Too early to take this dose',
              'details': {'available_from': '2026-11-09T07:00:00+06:00'},
            },
          }),
          422,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final dio = _buildMockDio(adapter);

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 77,
        actionId: NotificationService.takenActionId,
        payload: jsonEncode({'dose_log_id': '20261109_0800_med-1'}),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => 'fresh-token',
        dio: dio,
        plugin: plugin,
        nowProvider: () => DateTime(2026, 11, 9, 6, 30),
      );

      expect(result, isFalse);
      expect(adapter.requests.length, equals(1));
      expect(plugin.cancelledIds, isEmpty);
    });

    test('network error: leaves notification uncancelled', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'Offline',
        );
      });
      final dio = _buildMockDio(adapter);

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 88,
        actionId: NotificationService.takenActionId,
        payload: jsonEncode({'dose_log_id': '20261109_0800_med-1'}),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => 'fresh-token',
        dio: dio,
        plugin: plugin,
      );

      expect(result, isFalse);
      expect(adapter.requests.length, equals(1));
      expect(plugin.cancelledIds, isEmpty);
    });

    test('later-day reminder payload without dose_log_id: skips HTTP call and leaves notification', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        throw StateError('Should not make network request without dose_log_id');
      });
      final dio = _buildMockDio(adapter);

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 99,
        actionId: NotificationService.takenActionId,
        payload: jsonEncode({
          'type': 'medicine_reminder',
          'medicine_id': 'med-1',
          'route': '/medicines',
        }),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => 'fresh-token',
        dio: dio,
        plugin: plugin,
      );

      expect(result, isFalse);
      expect(adapter.requests, isEmpty);
      expect(plugin.cancelledIds, isEmpty);
    });

    test('unrelated actionId is ignored', () async {
      final plugin = _FakeActionPlugin();
      final adapter = _MockAdapter((options) async {
        throw StateError('Should not make network request for other actions');
      });
      final dio = _buildMockDio(adapter);

      final response = NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        id: 101,
        actionId: NotificationService.openAppActionId,
        payload: jsonEncode({'dose_log_id': '20261109_0800_med-1'}),
      );

      final result = await handleBackgroundTakenAction(
        response,
        initializeFirebase: () async {},
        getFreshIdToken: () async => 'fresh-token',
        dio: dio,
        plugin: plugin,
      );

      expect(result, isFalse);
      expect(adapter.requests, isEmpty);
      expect(plugin.cancelledIds, isEmpty);
    });

    test('NotificationService.initialize registers notificationTapBackground as background handler', () async {
      final plugin = _FakeActionPlugin();
      final service = NotificationService(plugin: plugin);

      await service.initialize();

      expect(
        plugin.registeredBackgroundCallback,
        equals(notificationTapBackground),
      );
      expect(
        plugin.registeredForegroundCallback,
        equals(NotificationService.handleNotificationTap),
      );
    });
  });
}
