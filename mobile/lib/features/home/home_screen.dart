import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/home/widgets/health_snapshot.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';


class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  bool _isLoading = false;
  String? _backendStatus;
  String? _errorMessage;

  bool _isBannerDismissed = false;
  bool _isResending = false;
  bool _isReloading = false;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final role = ref.read(sessionProvider).userProfile?.role;
      if (role == 'guardian') {
        ref.read(patientListProvider.notifier).refresh();
      } else {
        ref.read(todayDosesProvider.notifier).refresh();
        ref.read(healthSnapshotProvider.notifier).refresh();
      }
    }
  }

  bool _isEmailPasswordUser(User? user) {
    if (user == null) return false;
    try {
      final providers = user.providerData.map((p) => p.providerId).toList();
      if (providers.contains('google.com')) return false;
      if (providers.contains('password')) return true;
      return user.email != null && user.email!.isNotEmpty;
    } catch (_) {
      return user.email != null && user.email!.isNotEmpty;
    }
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

  Future<void> _resendVerificationEmail(User user) async {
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

  Future<void> _handleIVerified(User user) async {
    setState(() {
      _isReloading = true;
    });
    try {
      await user.reload();
    } catch (e) {
      debugPrint('Error reloading user: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isReloading = false;
          _isBannerDismissed = true;
        });
      }
    }
  }

  Future<void> _checkBackend() async {
    setState(() {
      _isLoading = true;
      _backendStatus = null;
      _errorMessage = null;
    });

    try {
      final response = await ref.read(apiClientProvider).get('/health');
      final data = response.data;
      setState(() {
        if (data is Map<String, dynamic>) {
          _backendStatus =
              'Status: ${data['status']}\nVersion: ${data['version']}\nFirestore: ${data['firestore']}\nTimestamp: ${data['timestamp']}';
        } else {
          _backendStatus = response.data.toString();
        }
      });
    } on ApiException catch (e) {
      setState(() {
        _errorMessage = '[${e.code}] ${e.message}';
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Unexpected error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildEmailVerificationBanner(
    BuildContext context,
    User user,
    AppLocalizations? l10n,
    ThemeData theme,
  ) {
    final resendLabel = _resendCooldown > 0
        ? (l10n?.resendEmailCountdown(_resendCooldown.toString()) ??
            'Resend (${_resendCooldown}s)')
        : (l10n?.resendEmail ?? 'Resend');

    return Container(
      key: const Key('home_email_verification_banner'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.25),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.error.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.mark_email_unread_outlined,
                size: 20,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n?.pleaseVerifyEmail ?? 'Please verify your email',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                key: const Key('email_banner_dismiss_button'),
                icon: const Icon(Icons.close_rounded, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                tooltip: l10n?.dismiss ?? 'Dismiss',
                onPressed: () => setState(() => _isBannerDismissed = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.tonal(
                key: const Key('email_banner_resend_button'),
                onPressed: (_resendCooldown > 0 || _isResending)
                    ? null
                    : () => _resendVerificationEmail(user),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                child: _isResending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(resendLabel),
              ),
              OutlinedButton(
                key: const Key('email_banner_verified_button'),
                onPressed: _isReloading ? null : () => _handleIVerified(user),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                child: _isReloading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n?.iVerified ?? 'I verified'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompleteProfilePrompt(
    BuildContext context,
    UserModel profile,
    AppLocalizations? l10n,
    ThemeData theme,
  ) {
    String subtitle;
    if (profile.role == 'guardian') {
      subtitle = l10n?.completeProfilePromptSubtitleGuardian ??
          'Add your WhatsApp number to receive emergency health alerts.';
    } else if (profile.role == 'doctor') {
      subtitle = l10n?.completeProfilePromptSubtitleDoctor ??
          'Add your BMDC registration number and specialty for verification.';
    } else {
      subtitle = l10n?.completeProfilePromptSubtitlePatient ??
          'Add your health info, blood group and emergency contact for better care.';
    }

    return Container(
      key: const Key('home_complete_profile_card'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 24.0),
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.assignment_ind_outlined,
                color: theme.colorScheme.tertiary,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n?.completeProfilePromptTitle ?? 'Complete your profile',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color:
                  theme.colorScheme.onTertiaryContainer.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              key: const Key('home_complete_profile_button'),
              onPressed: () {
                try {
                  context.push('/profile');
                } catch (_) {}
              },
              child: Text(
                l10n?.completeProfileButton ?? 'Complete Profile',
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final user = session.firebaseUser;
    bool isEmailVerified = false;
    try {
      isEmailVerified = user?.emailVerified ?? false;
    } catch (_) {
      isEmailVerified = true;
    }

    final shouldShowVerificationBanner = !_isBannerDismissed &&
        user != null &&
        !isEmailVerified &&
        _isEmailPasswordUser(user);

    final showProfilePrompt = session.status == SessionStatus.authenticated &&
        session.userProfile != null &&
        !session.userProfile!.isProfileComplete;

    final userName = session.userProfile?.name.isNotEmpty == true
        ? session.userProfile!.name
        : (user?.displayName?.isNotEmpty == true
            ? user!.displayName!
            : null);

    final welcomeText = userName != null
        ? (l10n?.homeGreeting(userName) ?? 'স্বাগতম, $userName!')
        : (l10n?.welcome ?? 'সেবাবন্ধুতে স্বাগতম');

    final userRole = session.userProfile?.role;
    final roleText = userRole != null
        ? (l10n?.homeRole(userRole) ?? 'ভূমিকা: $userRole')
        : null;

    final buttonText = l10n?.checkBackend ?? 'ব্যাকএন্ড পরীক্ষা করুন';
    final signOutText = l10n?.signOut ?? 'লগ আউট';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.appName ?? 'সেবাবন্ধু',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            key: const Key('home_appbar_profile_button'),
            tooltip: l10n?.profileTitle ?? 'Profile',
            icon: const Icon(Icons.person_outline_rounded),
            onPressed: () {
              try {
                context.push('/profile');
              } catch (_) {}
            },
          ),

          IconButton(
            key: const Key('home_appbar_sign_out_button'),
            tooltip: signOutText,
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (shouldShowVerificationBanner)
              _buildEmailVerificationBanner(context, user, l10n, theme),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24.0, vertical: 32.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (showProfilePrompt)
                        _buildCompleteProfilePrompt(
                            context, session.userProfile!, l10n, theme),
                      Icon(
                        Icons.favorite_rounded,
                        size: 64,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        welcomeText,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),

                if (roleText != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      roleText,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  l10n?.digitalHealthAssistant ?? 'ডিজিটাল স্বাস্থ্য সহকারী',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),

                // Sign Out Button
                OutlinedButton.icon(
                  key: const Key('home_sign_out_button'),
                  onPressed: () => ref.read(sessionProvider.notifier).signOut(),
                  icon: const Icon(Icons.logout_rounded, size: 20),
                  label: Text(signOutText),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 28),

                FilledButton.icon(
                  onPressed: _isLoading ? null : _checkBackend,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.cloud_done_outlined),
                  label: Text(buttonText),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                if (_backendStatus != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Backend Response',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 16),
                        SelectableText(
                          _backendStatus!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_errorMessage != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 20,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableText(
                            _errorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onErrorContainer,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                // Health Snapshot & Today's Medicines Cards (for patient)
                if (session.userProfile?.role == null ||
                    session.userProfile?.role == 'patient') ...[
                  const SizedBox(height: 24),
                  const HealthSnapshotCard(),
                  const TodayMedicinesCard(),
                ],
                // Connected Patients placeholder (for guardian)
                if (session.userProfile?.role == 'guardian') ...[
                  const SizedBox(height: 24),
                  _buildGuardianPatientsSection(context, l10n, theme),
                ],
              ],
            ),
          ),
        ),
      ),
    ],
  ),
),
);
}

  Widget _buildGuardianPatientsSection(
    BuildContext context,
    AppLocalizations? l10n,
    ThemeData theme,
  ) {
    final patientsAsync = ref.watch(patientListProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.people_outline_rounded,
              color: theme.colorScheme.primary,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              l10n?.connectedPatientsTitle ?? 'Connected Patients',
              key: const Key('connected_patients_heading'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        patientsAsync.when(
          loading: () => const Card(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
          error: (err, _) => Card(
            color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  Text(
                    err.toString(),
                    style: TextStyle(color: theme.colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () =>
                        ref.read(patientListProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(l10n?.retry ?? 'Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (patients) {
            if (patients.isEmpty) {
              return Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color:
                        theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      Icon(
                        Icons.elderly_rounded,
                        size: 48,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.noPatientsTitle ?? 'No patients connected',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n?.noPatientsDesc ??
                            'Connect with a patient using their invite code to monitor their health.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const Key('guardian_home_connect_button'),
                        onPressed: () => context.push('/family/connect'),
                        icon: const Icon(Icons.link_rounded),
                        label: Text(
                          l10n?.connectWithPatient ?? 'Connect with a patient',
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Column(
              children: patients.map((patient) {
                final isPending = patient.isPending;
                final statusText = isPending
                    ? (l10n?.familyStatusPending ?? 'Pending')
                    : (l10n?.familyStatusActive ?? 'Active');
                final statusColor =
                    isPending ? Colors.orange.shade800 : Colors.green.shade700;
                final statusBgColor =
                    isPending ? Colors.orange.shade50 : Colors.green.shade50;

                return Card(
                  key: Key('guardian_patient_card_${patient.id}'),
                  elevation: 2,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.6),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor:
                                  theme.colorScheme.secondaryContainer,
                              child: Icon(
                                Icons.person_rounded,
                                color: theme.colorScheme.onSecondaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    patient.name,
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: statusBgColor,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color:
                                            statusColor.withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Text(
                                      statusText,
                                      style:
                                          theme.textTheme.labelSmall?.copyWith(
                                        color: statusColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.dashboard_customize_outlined,
                                size: 20,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'dashboard coming soon',
                                  key: Key(
                                      'patient_dashboard_coming_soon_${patient.id}'),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
