import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';

enum SessionStatus {
  initial,
  loading,
  unauthenticated,
  unregistered,
  consentMissing,
  authenticated,
  serverError,
}

class SessionState {
  final SessionStatus status;
  final User? firebaseUser;
  final UserModel? userProfile;
  final String? errorMessage;

  const SessionState({
    required this.status,
    this.firebaseUser,
    this.userProfile,
    this.errorMessage,
  });

  const SessionState.initial()
      : status = SessionStatus.initial,
        firebaseUser = null,
        userProfile = null,
        errorMessage = null;

  const SessionState.loading({User? user})
      : status = SessionStatus.loading,
        firebaseUser = user,
        userProfile = null,
        errorMessage = null;

  const SessionState.unauthenticated()
      : status = SessionStatus.unauthenticated,
        firebaseUser = null,
        userProfile = null,
        errorMessage = null;

  const SessionState.unregistered(User user)
      : status = SessionStatus.unregistered,
        firebaseUser = user,
        userProfile = null,
        errorMessage = null;

  const SessionState.consentMissing(User user, UserModel profile)
      : status = SessionStatus.consentMissing,
        firebaseUser = user,
        userProfile = profile,
        errorMessage = null;

  const SessionState.authenticated(User user, UserModel profile)
      : status = SessionStatus.authenticated,
        firebaseUser = user,
        userProfile = profile,
        errorMessage = null;

  const SessionState.serverError(String message, {User? user})
      : status = SessionStatus.serverError,
        firebaseUser = user,
        userProfile = null,
        errorMessage = message;

  bool get isEmailVerified {
    final user = firebaseUser;
    if (user == null) return false;
    try {
      final providers = user.providerData.map((p) => p.providerId).toList();
      if (providers.contains('google.com')) return true;
      return user.emailVerified;
    } catch (_) {
      return user.emailVerified;
    }
  }
}

class SessionNotifier extends Notifier<SessionState> {
  StreamSubscription<User?>? _authSubscription;

  AuthRepository get _authRepository => ref.read(authRepositoryProvider);

  @override
  SessionState build() {
    _initAuthListener();
    ref.onDispose(() {
      _authSubscription?.cancel();
    });
    return const SessionState.initial();
  }

  void _updateState(SessionState newState) {
    if (kDebugMode) {
      debugPrint('[SESSION STATE] ${state.status} -> ${newState.status}');
    }
    state = newState;
  }

  void _initAuthListener() {
    _authSubscription?.cancel();
    _authSubscription = _authRepository.authStateChanges().listen((user) {
      if (user == null) {
        _updateState(const SessionState.unauthenticated());
      } else {
        checkSession(user);
      }
    });
  }

  Future<void> checkSession(User user) async {
    _updateState(SessionState.loading(user: user));
    try {
      // Ensure the token is resolved before calling GET /me so the Dio interceptor always has a token
      try {
        await user.getIdToken();
      } catch (tokenErr) {
        debugPrint('Token resolution warning before /me: $tokenErr');
      }

      final profile = await _authRepository.getMyProfile();
      if (profile == null) {
        _updateState(SessionState.unregistered(user));
      } else if (!profile.consentGiven) {
        _updateState(SessionState.consentMissing(user, profile));
      } else {
        _updateState(SessionState.authenticated(user, profile));
        unawaited(registerFcmToken(user));
      }
    } on ApiException catch (e, st) {
      debugPrint('Session check ApiException [${e.code}] (${e.statusCode}): ${e.message}\n$st');
      if (e.statusCode == 404 || e.code == 'NOT_REGISTERED') {
        _updateState(SessionState.unregistered(user));
      } else {
        _updateState(SessionState.serverError(e.message, user: user));
      }
    } catch (e, st) {
      debugPrint('Session check unexpected error: $e\n$st');
      _updateState(SessionState.serverError(e.toString(), user: user));
    }
  }

  Future<void> retry() async {
    final user = state.firebaseUser ?? _authRepository.currentUser;
    if (user != null) {
      await checkSession(user);
    } else {
      _updateState(const SessionState.unauthenticated());
    }
  }

  Future<bool> reloadUser() async {
    final user = _authRepository.currentUser ?? state.firebaseUser;
    if (user != null) {
      try {
        await user.reload();
        final refreshedUser = _authRepository.currentUser ?? user;
        if (state.userProfile != null) {
          _updateState(SessionState.authenticated(refreshedUser, state.userProfile!));
        } else {
          await checkSession(refreshedUser);
        }
        return refreshedUser.emailVerified;
      } catch (e) {
        debugPrint('Error reloading user: $e');
      }
    }
    return false;
  }

  Future<void> register(RegisterRequest request) async {
    final user = state.firebaseUser ?? _authRepository.currentUser;
    if (user == null) {
      _updateState(const SessionState.unauthenticated());
      return;
    }

    _updateState(SessionState.loading(user: user));
    try {
      final profile = await _authRepository.registerUser(request);
      if (!profile.consentGiven) {
        _updateState(SessionState.consentMissing(user, profile));
      } else {
        _updateState(SessionState.authenticated(user, profile));
        unawaited(registerFcmToken(user));
      }
    } catch (e, st) {
      debugPrint('register failed: $e\n$st');
      _updateState(SessionState.serverError(e.toString(), user: user));
      rethrow;
    }
  }

  Future<void> giveConsent() async {
    final user = state.firebaseUser ?? _authRepository.currentUser;
    final currentProfile = state.userProfile;
    if (user == null) {
      _updateState(const SessionState.unauthenticated());
      return;
    }

    _updateState(SessionState.loading(user: user));
    try {
      final consentGiven = await _authRepository.recordConsent(consentGiven: true);
      final updatedProfile = (currentProfile ??
              UserModel(
                uid: user.uid,
                name: user.displayName ?? '',
                email: user.email,
                role: 'patient',
              ))
          .copyWith(consentGiven: consentGiven);

      _updateState(SessionState.authenticated(user, updatedProfile));
      unawaited(registerFcmToken(user));
    } catch (e, st) {
      debugPrint('giveConsent failed: $e\n$st');
      _updateState(SessionState.serverError(e.toString(), user: user));
      rethrow;
    }
  }

  Future<void> registerFcmToken(User user) async {
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final isAuthorized =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;

      if (isAuthorized) {
        // ignore: deprecated_member_use
        final token = await messaging.getToken();
        if (token != null && token.isNotEmpty) {
          final platform = defaultTargetPlatform == TargetPlatform.android
              ? 'android'
              : defaultTargetPlatform == TargetPlatform.iOS
                  ? 'ios'
                  : 'web';
          await _authRepository.updateFcmToken(
            token: token,
            deviceId: user.uid,
            platform: platform,
          );
        }
      }
    } catch (e) {
      debugPrint('FCM Token registration skipped or failed: $e');
    }
  }

  void updateUserProfile(UserModel updatedProfile) {
    final user = state.firebaseUser ?? _authRepository.currentUser;
    if (user != null) {
      _updateState(SessionState.authenticated(user, updatedProfile));
    }
  }

  Future<void> signOut() async {
    await _authRepository.signOut();
    _updateState(const SessionState.unauthenticated());
  }
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(() {
  return SessionNotifier();
});

final authStateProvider = StreamProvider<User?>((ref) {
  final authRepo = ref.watch(authRepositoryProvider);
  return authRepo.authStateChanges();
});
