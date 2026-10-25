import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';

class AuthInterceptor extends Interceptor {
  final Dio dio;
  final FirebaseAuth? auth;

  AuthInterceptor({
    required this.dio,
    this.auth,
  });

  FirebaseAuth? get _firebaseAuth {
    if (auth != null) return auth;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final firebaseAuth = _firebaseAuth;
    final user = firebaseAuth?.currentUser;
    if (user != null) {
      try {
        final token = await user.getIdToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
      } catch (e) {
        // Proceed without token if retrieval fails
        // ignore: avoid_print
        print('AuthInterceptor: Failed to get ID token: $e');
      }
    }
    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final is401 = err.response?.statusCode == 401;
    final alreadyRetried = err.requestOptions.extra['auth_retried'] == true;

    if (is401 && !alreadyRetried) {
      final firebaseAuth = _firebaseAuth;
      final user = firebaseAuth?.currentUser;
      if (user != null) {
        try {
          final newToken = await user.getIdToken(true);
          if (newToken != null && newToken.isNotEmpty) {
            final requestOptions = err.requestOptions;
            requestOptions.headers['Authorization'] = 'Bearer $newToken';
            requestOptions.extra['auth_retried'] = true;

            final response = await dio.fetch(requestOptions);
            return handler.resolve(response);
          }
        } catch (e) {
          // Token refresh failed, continue with original error
          // ignore: avoid_print
          print('AuthInterceptor: Failed to refresh token on 401: $e');
        }
      }
    }

    return handler.next(err);
  }
}
