import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  bool _isReloading = false;
  bool _isResending = false;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldownTimer() {
    _cooldownTimer?.cancel();
    setState(() {
      _resendCooldown = 60;
    });
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_resendCooldown > 1) {
          _resendCooldown--;
        } else {
          _resendCooldown = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _handleResend(User user) async {
    if (_resendCooldown > 0 || _isResending) return;

    setState(() {
      _isResending = true;
    });

    try {
      await user.sendEmailVerification();
      _startCooldownTimer();
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final email = user.email ?? '';
        final message = l10n?.verificationEmailSent(email) ??
            'Verification email sent to $email. Check your spam folder too.';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error resending email verification: $e');
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final message = l10n?.verificationEmailFailed ??
            'Failed to send verification email. Please try again.';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  Future<void> _handleIVerified() async {
    if (_isReloading) return;

    setState(() {
      _isReloading = true;
    });

    try {
      final isVerified =
          await ref.read(sessionProvider.notifier).reloadUser();

      if (!isVerified && mounted) {
        final l10n = AppLocalizations.of(context);
        final message = l10n?.emailNotVerifiedYet ??
            'Email is not verified yet. Please check your inbox and click the verification link.';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isReloading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final user = session.firebaseUser ??
        ref.read(authRepositoryProvider).currentUser;

    final userEmail = user?.email ?? '';

    final resendLabel = _resendCooldown > 0
        ? (l10n?.resendEmailCountdown(_resendCooldown.toString()) ??
            'Resend (${_resendCooldown}s)')
        : (l10n?.resendEmail ?? 'Resend');

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.appName ?? 'ShebaBondhu'),
        actions: [
          IconButton(
            key: const Key('verify_email_signout_icon'),
            icon: const Icon(Icons.logout_rounded),
            tooltip: l10n?.signOut ?? 'Sign out',
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                color: theme.colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 32.0,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer
                              .withValues(alpha: 0.4),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.mark_email_unread_rounded,
                          size: 54,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        l10n?.verifyEmailTitle ?? 'Verify Your Email',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.verifyEmailDescription(userEmail) ??
                            'A verification link has been sent to $userEmail. Please verify your email before accessing the home page.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          key: const Key('verify_email_reload_button'),
                          onPressed: _isReloading ? null : _handleIVerified,
                          icon: _isReloading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline_rounded),
                          label: Text(
                            l10n?.iVerified ?? 'I verified',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          key: const Key('verify_email_resend_button'),
                          onPressed: (_resendCooldown > 0 ||
                                  _isResending ||
                                  user == null)
                              ? null
                              : () => _handleResend(user),
                          icon: _isResending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send_rounded),
                          label: Text(
                            resendLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        key: const Key('verify_email_signout_button'),
                        onPressed: () =>
                            ref.read(sessionProvider.notifier).signOut(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: Text(l10n?.signOut ?? 'Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
