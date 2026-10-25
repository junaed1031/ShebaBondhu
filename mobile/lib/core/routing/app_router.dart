import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/auth/screens/consent_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/login_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step1_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/register_step2_screen.dart';
import 'package:sheba_bondhu/features/auth/screens/verify_email_screen.dart';
import 'package:sheba_bondhu/features/home/home_screen.dart';
import 'package:sheba_bondhu/features/profile/screens/profile_screen.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen<SessionState>(
      sessionProvider,
      (previous, next) => notifyListeners(),
    );
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final session = _ref.read(sessionProvider);
    final location = state.matchedLocation;

    final isLoggingIn = location == '/login';
    final isRegistering = location == '/register';
    final isConsenting = location == '/consent';
    final isVerifyingEmail = location == '/verify-email';

    switch (session.status) {
      case SessionStatus.initial:
        return null;

      case SessionStatus.unauthenticated:
        return isLoggingIn ? null : '/login';

      case SessionStatus.unregistered:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        return isRegistering ? null : '/register';

      case SessionStatus.consentMissing:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        return isConsenting ? null : '/consent';

      case SessionStatus.authenticated:
        if (!session.isEmailVerified) {
          return isVerifyingEmail ? null : '/verify-email';
        }
        if (isConsenting) {
          return '/register-step2';
        }
        if (isLoggingIn || isRegistering || isVerifyingEmail || location == '/') {
          return '/home';
        }
        return null;

      case SessionStatus.loading:
        return null;

      case SessionStatus.serverError:
        // Always redirect to /login where the full-screen retry view is displayed
        return isLoggingIn ? null : '/login';
    }
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    initialLocation: '/login',
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(
        path: '/',
        name: 'root',
        redirect: (context, state) => '/home',
      ),
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterStep1Screen(),
      ),
      GoRoute(
        path: '/register-step2',
        name: 'register-step2',
        builder: (context, state) => const RegisterStep2Screen(),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/consent',
        name: 'consent',
        builder: (context, state) => const ConsentScreen(),
      ),
      GoRoute(
        path: '/verify-email',
        name: 'verify-email',
        builder: (context, state) => const VerifyEmailScreen(),
      ),
    ],
  );
});


// Backward compatibility accessor
GoRouter get appRouter => GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          name: 'home',
          builder: (context, state) => const HomeScreen(),
        ),
      ],
    );
