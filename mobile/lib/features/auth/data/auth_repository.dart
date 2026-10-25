import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';

class AuthRepository {
  final ApiClient apiClient;
  final FirebaseAuth? firebaseAuth;

  AuthRepository({
    required this.apiClient,
    this.firebaseAuth,
  });

  FirebaseAuth get auth {
    return firebaseAuth ?? FirebaseAuth.instance;
  }

  Stream<User?> authStateChanges() {
    try {
      return auth.authStateChanges();
    } catch (_) {
      return Stream.value(null);
    }
  }

  User? get currentUser {
    try {
      return auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    return await auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  bool _googleSignInInitialized = false;

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleSignInInitialized) return;
    try {
      await GoogleSignIn.instance.initialize(
        serverClientId:
            '779216948735-pop5o9uccldu3q35o1ir6lntj8a1vlfi.apps.googleusercontent.com',
      );
      _googleSignInInitialized = true;
    } catch (e, st) {
      debugPrint('GoogleSignIn.initialize notice: $e\n$st');
    }
  }

  Future<UserCredential?> signInWithGoogle() async {
    try {
      await _ensureGoogleSignInInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final authData = account.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: authData.idToken,
      );
      return await auth.signInWithCredential(credential);
    } catch (e, st) {
      debugPrint(
          'GoogleSignIn.authenticate failed, trying signInWithProvider fallback: $e\n$st');
      try {
        final googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        if (kIsWeb) {
          return await auth.signInWithPopup(googleProvider);
        } else {
          return await auth.signInWithProvider(googleProvider);
        }
      } catch (fallbackError, fallbackSt) {
        debugPrint(
            'Google signInWithProvider fallback failed: $fallbackError\n$fallbackSt');
        rethrow;
      }
    }
  }

  Future<void> signOut() async {
    await auth.signOut();
  }

  Future<UserModel> registerUser(RegisterRequest request) async {
    try {
      final response = await apiClient.post(
        '/auth/register',
        data: request.toJson(),
      );
      final data = response.data as Map<String, dynamic>;
      return UserModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<UserModel?> getMyProfile() async {
    try {
      final response = await apiClient.get('/me');
      final data = response.data as Map<String, dynamic>;
      return UserModel.fromJson(data);
    } on ApiException catch (e) {
      if (e.statusCode == 404 || e.code == 'NOT_REGISTERED') {
        return null;
      }
      rethrow;
    }
  }

  Future<bool> recordConsent({bool consentGiven = true}) async {
    try {
      final response = await apiClient.post(
        '/me/consent',
        data: {'consent_given': consentGiven},
      );
      final data = response.data as Map<String, dynamic>;
      return data['consent_given'] as bool? ?? consentGiven;
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }

  Future<void> updateFcmToken({
    required String token,
    required String deviceId,
    String platform = 'android',
  }) async {
    try {
      await apiClient.put(
        '/notifications/fcm-token',
        data: {
          'token': token,
          'device_id': deviceId,
          'platform': platform,
        },
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return AuthRepository(apiClient: apiClient);
});
