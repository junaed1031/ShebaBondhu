import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_repository.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  static const double _maxContentWidth = 480;

  int _resendCooldown = 0;
  Timer? _cooldownTimer;
  bool _isReloading = false;
  bool _isResending = false;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  AppLocalizations _l10n(BuildContext context) {
    return AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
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
        final l10n = _l10n(context);
        final email = user.email ?? '';
        final message = l10n.verificationEmailSent(email);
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
        final l10n = _l10n(context);
        final appColors = AppColors.of(context);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.verificationEmailFailed,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: appColors.onDanger,
                  ),
            ),
            backgroundColor: appColors.danger,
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
        final l10n = _l10n(context);
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.emailNotVerifiedYet),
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
    final l10n = _l10n(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final session = ref.watch(sessionProvider);
    final user =
        session.firebaseUser ?? ref.read(authRepositoryProvider).currentUser;

    final userEmail = user?.email ?? '';

    final resendLabel = _resendCooldown > 0
        ? l10n.resendEmailCountdown(_resendCooldown.toString())
        : l10n.resendEmail;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appName),
        actions: [
          IconButton(
            key: const Key('verify_email_signout_icon'),
            icon: const Icon(Icons.logout_rounded),
            tooltip: l10n.signOut,
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: AppCard(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Illustration-like Icon Badge
                    SizedBox(
                      width: 80,
                      height: 80,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.35,
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.mark_email_unread_rounded,
                              size: 32,
                              color: colorScheme.primary,
                            ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: appColors.successContainer,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                              child: Icon(
                                Icons.verified_outlined,
                                size: 16,
                                color: appColors.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    Text(
                      l10n.verifyEmailTitle,
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    Text(
                      l10n.verifyEmailDescription(userEmail),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Clear 3-step Instructions Box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: AppRadius.buttonBorder,
                        border: Border.all(
                          color: colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _InstructionStepRow(
                            number: '1',
                            text: l10n.verifyEmailStep1,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _InstructionStepRow(
                            number: '2',
                            text: l10n.verifyEmailStep2,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _InstructionStepRow(
                            number: '3',
                            text: l10n.verifyEmailStep3,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Primary Action: I Verified
                    PrimaryButton(
                      buttonKey: const Key('verify_email_reload_button'),
                      label: l10n.iVerified,
                      icon: Icons.check_circle_outline_rounded,
                      isLoading: _isReloading,
                      onPressed: _handleIVerified,
                    ),
                    const SizedBox(height: AppSpacing.sm),

                    // Secondary Action: Resend with Cooldown
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('verify_email_resend_button'),
                        onPressed:
                            (_resendCooldown > 0 || _isResending || user == null)
                                ? null
                                : () => _handleResend(user),
                        icon: _isResending
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(resendLabel),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),

                    // Sign Out Button
                    TextButton.icon(
                      key: const Key('verify_email_signout_button'),
                      onPressed: () =>
                          ref.read(sessionProvider.notifier).signOut(),
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: Text(l10n.signOut),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InstructionStepRow extends StatelessWidget {
  final String number;
  final String text;

  const _InstructionStepRow({
    required this.number,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            number,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}
