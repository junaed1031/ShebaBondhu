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
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/screens/guardian_dashboard_screen.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/patient_medicine_status.dart';
import 'package:sheba_bondhu/features/home/widgets/health_snapshot.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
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
              child: userRole == 'guardian'
                  ? _buildGuardianHomeBody(
                      context: context,
                      l10n: l10n,
                      theme: theme,
                      session: session,
                      showProfilePrompt: showProfilePrompt,
                      welcomeText: welcomeText,
                    )
                  : Center(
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

  Widget _buildGuardianHomeBody({
    required BuildContext context,
    required AppLocalizations? l10n,
    required ThemeData theme,
    required SessionState session,
    required bool showProfilePrompt,
    required String welcomeText,
  }) {
    ref.listen<int>(guardianPushRefreshProvider, (previous, next) {
      if (previous != next && mounted) {
        ref.read(patientListProvider.notifier).refresh();
      }
    });

    final patientsAsync = ref.watch(patientListProvider);

    return RefreshIndicator(
      key: const Key('guardian_home_refresh_indicator'),
      onRefresh: () => ref.read(patientListProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
        children: [
          if (showProfilePrompt && session.userProfile != null)
            _buildCompleteProfilePrompt(
              context,
              session.userProfile!,
              l10n,
              theme,
            ),
          Text(
            welcomeText,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 18),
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
                  fontSize: 19,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          patientsAsync.when(
            loading: () => Container(
              key: const Key('guardian_home_loading'),
              padding: const EdgeInsets.symmetric(vertical: 40),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(
                    l10n?.loadingPatients ?? 'Loading connected patients...',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            error: (err, _) => Card(
              key: const Key('guardian_home_error'),
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.4),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: theme.colorScheme.error,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n?.failedToLoadPatients ??
                          'Could not load connected patients',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      key: const Key('guardian_home_retry_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(120, 48),
                      ),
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
              final activePatients =
                  patients.where((p) => p.isActive).toList();
              if (activePatients.isEmpty) {
                return Card(
                  key: const Key('guardian_home_empty'),
                  elevation: 1,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: theme.colorScheme.outlineVariant
                          .withValues(alpha: 0.6),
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
                            fontSize: 18,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n?.noPatientsDesc ??
                              'Connect with a patient using their invite code to monitor their health.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          key: const Key('guardian_home_connect_button'),
                          onPressed: () {
                            final router = GoRouter.maybeOf(context);
                            if (router != null) {
                              router.go('/family');
                            } else {
                              NotificationService.openFamilyTab();
                            }
                          },
                          icon: const Icon(Icons.people_outline_rounded),
                          label: Text(
                            l10n?.goToFamilyToConnect ??
                                'Go to Family tab to connect',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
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
                children: activePatients.map((patient) {
                  final chipKind =
                      mapAdherenceStatusToChip(patient.todayStatus);
                  final targetId = patient.patientId.isNotEmpty
                      ? patient.patientId
                      : patient.id;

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
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        final router = GoRouter.maybeOf(context);
                        if (router != null) {
                          final encodedName =
                              Uri.encodeComponent(patient.name);
                          router.push(
                            '/guardian/patients/$targetId?name=$encodedName',
                          );
                        } else {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => GuardianDashboardScreen(
                                patientId: targetId,
                                initialPatientName: patient.name,
                              ),
                            ),
                          );
                        }
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 76),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 14.0,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor:
                                    theme.colorScheme.secondaryContainer,
                                child: Icon(
                                  Icons.person_rounded,
                                  color:
                                      theme.colorScheme.onSecondaryContainer,
                                  size: 26,
                                ),
                              ),
                              const SizedBox(width: 14),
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
                                    const SizedBox(height: 6),
                                    GuardianAdherenceStatusChip(
                                      kind: chipKind,
                                      chipKey: Key(
                                        'guardian_patient_status_chip_${patient.id}',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                                size: 28,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
