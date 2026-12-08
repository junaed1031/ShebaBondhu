import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_dashboard_screen.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/screens/guardian_dashboard_screen.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/patient_medicine_status.dart';
import 'package:sheba_bondhu/features/home/widgets/family_status_card.dart';
import 'package:sheba_bondhu/features/home/widgets/health_snapshot.dart';
import 'package:sheba_bondhu/features/home/widgets/medicine_card.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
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
      } else if (role != 'doctor') {
        ref.read(todayDosesProvider.notifier).refresh();
        ref.read(healthSnapshotProvider.notifier).refresh();
        ref.read(guardianListProvider.notifier).refresh();
      }
    }
  }

  Future<void> _refreshPatientHome() async {
    await Future.wait([
      ref.read(todayDosesProvider.notifier).refresh(),
      ref.read(healthSnapshotProvider.notifier).refresh(),
      ref.read(guardianListProvider.notifier).refresh(),
    ]);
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
        final l10n = AppLocalizations.of(context) ??
            lookupAppLocalizations(const Locale('bn'));
        final email = user.email ?? '';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.verificationEmailSent(email)),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error resending email verification: $e');
      if (mounted) {
        final l10n = AppLocalizations.of(context) ??
            lookupAppLocalizations(const Locale('bn'));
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

  Widget _buildEmailVerificationBanner(
    BuildContext context,
    User user,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final appColors = AppColors.of(context);
    final resendLabel = _resendCooldown > 0
        ? l10n.resendEmailCountdown(_resendCooldown.toString())
        : l10n.resendEmail;

    return Container(
      key: const Key('home_email_verification_banner'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: appColors.warningContainer,
        border: Border(
          bottom: BorderSide(
            color: appColors.warning.withValues(alpha: 0.35),
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.mark_email_unread_outlined,
                size: 20,
                color: appColors.onWarningContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.pleaseVerifyEmail,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: appColors.onWarningContainer,
                  ),
                ),
              ),
              IconButton(
                key: const Key('email_banner_dismiss_button'),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: appColors.onWarningContainer,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: l10n.dismiss,
                onPressed: () => setState(() => _isBannerDismissed = true),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              FilledButton.tonal(
                key: const Key('email_banner_resend_button'),
                onPressed: (_resendCooldown > 0 || _isResending)
                    ? null
                    : () => _resendVerificationEmail(user),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                ),
                child: _isResending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(resendLabel),
              ),
              OutlinedButton(
                key: const Key('email_banner_verified_button'),
                onPressed: _isReloading ? null : () => _handleIVerified(user),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                ),
                child: _isReloading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.iVerified),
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
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final String subtitle;
    if (profile.role == 'guardian') {
      subtitle = l10n.completeProfilePromptSubtitleGuardian;
    } else if (profile.role == 'doctor') {
      subtitle = l10n.completeProfilePromptSubtitleDoctor;
    } else {
      subtitle = l10n.completeProfilePromptSubtitlePatient;
    }

    return AppCard(
      key: const Key('home_complete_profile_card'),
      backgroundColor: colorScheme.tertiaryContainer.withValues(alpha: 0.45),
      borderColor: colorScheme.tertiary.withValues(alpha: 0.35),
      title: l10n.completeProfilePromptTitle,
      icon: Icons.assignment_ind_outlined,
      iconColor: colorScheme.tertiary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onTertiaryContainer,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              key: const Key('home_complete_profile_button'),
              onPressed: () {
                try {
                  context.push('/profile');
                } catch (_) {}
              },
              child: Text(l10n.completeProfileButton),
            ),
          ),
        ],
      ),
    );
  }

  (IconData, String) _timeGreeting(
    DateTime now,
    String? userName,
    AppLocalizations l10n,
  ) {
    final hour = now.hour;
    if (hour >= 5 && hour < 12) {
      return (
        Icons.wb_sunny_outlined,
        userName != null
            ? l10n.greetingMorningWithName(userName)
            : l10n.greetingMorning,
      );
    }
    if (hour >= 12 && hour < 17) {
      return (
        Icons.light_mode_outlined,
        userName != null
            ? l10n.greetingAfternoonWithName(userName)
            : l10n.greetingAfternoon,
      );
    }
    if (hour >= 17 && hour < 21) {
      return (
        Icons.nights_stay_outlined,
        userName != null
            ? l10n.greetingEveningWithName(userName)
            : l10n.greetingEvening,
      );
    }
    return (
      Icons.bedtime_outlined,
      userName != null
          ? l10n.greetingNightWithName(userName)
          : l10n.greetingNight,
    );
  }

  String _formatTodayDate(DateTime now, String locale) {
    try {
      return localizeDigits(DateFormat.yMMMMEEEEd(locale).format(now), locale);
    } catch (_) {
      return localizeDigits(DateFormat.yMMMd().format(now), locale);
    }
  }

  Widget _buildGreetingHeader({
    required BuildContext context,
    required AppLocalizations l10n,
    required ThemeData theme,
    required String? userName,
  }) {
    final colorScheme = theme.colorScheme;
    final now = DateTime.now();
    final (greetingIcon, greetingText) = _timeGreeting(now, userName, l10n);
    final dateText = _formatTodayDate(now, l10n.localeName);

    return Column(
      key: const Key('home_greeting_header'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (userName != null)
          Row(
            children: [
              Icon(
                greetingIcon,
                size: 24,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  greetingText,
                  style: theme.textTheme.headlineSmall,
                ),
              ),
            ],
          )
        else ...[
          Row(
            children: [
              Icon(
                greetingIcon,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  greetingText,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.welcome,
            style: theme.textTheme.headlineSmall,
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                dateText,
                key: const Key('home_greeting_date'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPatientHomeBody({
    required BuildContext context,
    required AppLocalizations l10n,
    required ThemeData theme,
    required SessionState session,
    required bool showProfilePrompt,
    required String? userName,
  }) {
    final userRole = session.userProfile?.role;
    final isPatientView = userRole == null || userRole == 'patient';

    return RefreshIndicator(
      key: const Key('patient_home_refresh_indicator'),
      onRefresh: _refreshPatientHome,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (showProfilePrompt && session.userProfile != null) ...[
            _buildCompleteProfilePrompt(
              context,
              session.userProfile!,
              l10n,
              theme,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          _buildGreetingHeader(
            context: context,
            l10n: l10n,
            theme: theme,
            userName: userName,
          ),
          if (isPatientView) ...[
            const SizedBox(height: AppSpacing.xl),
            const TodayMedicinesCard(),
            const SizedBox(height: AppSpacing.xl),
            const HealthSnapshotCard(),
            const SizedBox(height: AppSpacing.xl),
            const FamilyStatusCard(),
          ],
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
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

    final profileName = session.userProfile?.name.trim();
    String? userName =
        (profileName != null && profileName.isNotEmpty) ? profileName : null;
    if (userName == null && user != null) {
      try {
        final displayName = user.displayName?.trim();
        if (displayName != null && displayName.isNotEmpty) {
          userName = displayName;
        }
      } catch (_) {}
    }

    final welcomeText = userName != null
        ? l10n.homeGreeting(userName)
        : l10n.welcome;
    final userRole = session.userProfile?.role;

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.appName,
        profileButtonKey: const Key('home_appbar_profile_button'),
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
                  : userRole == 'doctor'
                      ? DoctorDashboardBody(
                          profile: session.userProfile,
                          welcomeText: welcomeText,
                          completeProfilePrompt:
                              showProfilePrompt && session.userProfile != null
                                  ? _buildCompleteProfilePrompt(
                                      context,
                                      session.userProfile!,
                                      l10n,
                                      theme,
                                    )
                                  : null,
                        )
                      : _buildPatientHomeBody(
                          context: context,
                          l10n: l10n,
                          theme: theme,
                          session: session,
                          showProfilePrompt: showProfilePrompt,
                          userName: userName,
                        ),
            ),
          ],
        ),
      ),
    );
  }

  String _extractInitials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return String.fromCharCode(parts[0].runes.first).toUpperCase();
    }
    final first = String.fromCharCode(parts.first.runes.first).toUpperCase();
    final last = String.fromCharCode(parts.last.runes.first).toUpperCase();
    return '$first$last';
  }

  Widget _buildGuardianHomeBody({
    required BuildContext context,
    required AppLocalizations l10n,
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
    final colorScheme = theme.colorScheme;

    return RefreshIndicator(
      key: const Key('guardian_home_refresh_indicator'),
      onRefresh: () => ref.read(patientListProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (showProfilePrompt && session.userProfile != null) ...[
            _buildCompleteProfilePrompt(
              context,
              session.userProfile!,
              l10n,
              theme,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          Text(
            welcomeText,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(
            key: const Key('connected_patients_heading'),
            title: l10n.connectedPatientsTitle,
            icon: Icons.people_outline_rounded,
          ),
          const SizedBox(height: AppSpacing.sm),
          patientsAsync.when(
            loading: () => LoadingView(
              key: const Key('guardian_home_loading'),
              message: l10n.loadingPatients,
            ),
            error: (err, _) => AppCard(
              child: ErrorStateView(
                key: const Key('guardian_home_error'),
                message: l10n.failedToLoadPatients,
                retryLabel: l10n.retry,
                retryButtonKey: const Key('guardian_home_retry_button'),
                onRetry: () => ref.read(patientListProvider.notifier).refresh(),
              ),
            ),
            data: (patients) {
              final activePatients =
                  patients.where((p) => p.isActive).toList();
              if (activePatients.isEmpty) {
                return AppCard(
                  child: EmptyStateView(
                    key: const Key('guardian_home_empty'),
                    icon: Icons.elderly_rounded,
                    title: l10n.noPatientsTitle,
                    message: l10n.noPatientsDesc,
                    actionLabel: l10n.connectWithCode,
                    actionIcon: Icons.qr_code_rounded,
                    actionButtonKey: const Key('guardian_home_connect_button'),
                    onAction: () {
                      final router = GoRouter.maybeOf(context);
                      if (router != null) {
                        router.go('/family');
                      } else {
                        NotificationService.openFamilyTab();
                      }
                    },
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
                  final lastUpdateText = patient.createdAt.isNotEmpty
                      ? formatReadingDateTime(
                          patient.createdAt,
                          locale: l10n.localeName,
                        )
                      : '';

                  return AppCard(
                    key: Key('guardian_patient_card_${patient.id}'),
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    onTap: () {
                      final router = GoRouter.maybeOf(context);
                      if (router != null) {
                        final encodedName = Uri.encodeComponent(patient.name);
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
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.onPrimaryContainer,
                          child: Text(
                            _extractInitials(patient.name),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                patient.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              GuardianAdherenceStatusChip(
                                kind: chipKind,
                                chipKey: Key(
                                  'guardian_patient_status_chip_${patient.id}',
                                ),
                              ),
                              if (lastUpdateText.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.schedule_rounded,
                                      size: 14,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Flexible(
                                      child: Text(
                                        lastUpdateText,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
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
