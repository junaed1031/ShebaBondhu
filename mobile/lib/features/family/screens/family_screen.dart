import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/family/widgets/guardian_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class FamilyScreen extends ConsumerStatefulWidget {
  const FamilyScreen({super.key});

  @override
  ConsumerState<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends ConsumerState<FamilyScreen> {
  bool _isActionLoading = false;

  Future<void> _handleAccept(String linkId) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isActionLoading = true);
    try {
      await ref.read(guardianListProvider.notifier).accept(linkId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.requestAccepted ?? 'Guardian request accepted',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _handleDecline(String linkId) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isActionLoading = true);
    try {
      await ref.read(guardianListProvider.notifier).decline(linkId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.requestDeclined ?? 'Guardian request declined',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _handleRevoke(String linkId, bool isPatient) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isActionLoading = true);
    try {
      if (isPatient) {
        await ref.read(guardianListProvider.notifier).revoke(linkId);
      } else {
        await ref.read(patientListProvider.notifier).revoke(linkId);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isPatient
                  ? (l10n?.guardianRemoved ?? 'Guardian removed successfully')
                  : (l10n?.patientRemoved ?? 'Disconnected from patient'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Future<void> _handleInviteClick() async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(inviteCodeProvider.notifier).generateCode();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.generateCodeFailed ?? 'Failed to generate invite code',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolvedL10n = l10n ?? lookupAppLocalizations(const Locale('bn'));
    final session = ref.watch(sessionProvider);
    final isGuardian = session.userProfile?.role == 'guardian';

    return Scaffold(
      appBar: AppTopBar(
        title: isGuardian
            ? resolvedL10n.familyTitleGuardian
            : resolvedL10n.familyTitle,
      ),
      body: SafeArea(
        child: isGuardian
            ? _buildGuardianView(context, l10n)
            : _buildPatientView(context, l10n),
      ),
    );
  }

  Widget _buildPatientView(BuildContext context, AppLocalizations? l10n) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final guardiansAsync = ref.watch(guardianListProvider);
    final inviteState = ref.watch(inviteCodeProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(guardianListProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        children: [
          if (inviteState.inviteCode != null)
            InviteCard(
              inviteCode: inviteState.inviteCode!,
              onDismiss: () => ref.read(inviteCodeProvider.notifier).clear(),
              onGenerateNew: _handleInviteClick,
              isLoading: inviteState.isLoading,
            )
          else
            PrimaryButton(
              buttonKey: const Key('invite_guardian_button'),
              label: inviteState.isLoading
                  ? (l10n?.generatingCode ?? 'Generating code...')
                  : (l10n?.inviteGuardian ?? 'Invite a guardian'),
              icon: Icons.person_add_rounded,
              isLoading: inviteState.isLoading,
              onPressed: _handleInviteClick,
            ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: appColors.infoContainer.withValues(alpha: 0.45),
              borderRadius: AppRadius.buttonBorder,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.visibility_outlined,
                  size: 20,
                  color: appColors.info,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n?.familyGuardianVisibilityNote ??
                        'Guardians can view your medicine adherence, vitals, and emergency alerts.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          guardiansAsync.when(
            loading: () => LoadingView(
              message: l10n?.loadingGuardians ?? 'Loading family status...',
            ),
            error: (err, stack) => ErrorStateView(
              message: err.toString(),
              onRetry: () => ref.read(guardianListProvider.notifier).refresh(),
              retryButtonKey: const Key('family_retry_button'),
            ),
            data: (guardians) {
              if (guardians.isEmpty) {
                return EmptyStateView(
                  icon: Icons.family_restroom_rounded,
                  title: l10n?.noGuardiansTitle ?? 'No guardians connected',
                  message: l10n?.noGuardiansDesc ??
                      'Invite a family member or caregiver to monitor your health and receive alerts.',
                );
              }

              final pendingList =
                  guardians.where((g) => g.isPending).toList();
              final activeList = guardians.where((g) => g.isActive).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (pendingList.isNotEmpty) ...[
                    SectionHeader(
                      title: l10n?.pendingRequestsTitle ?? 'Pending Requests',
                      icon: Icons.pending_actions_rounded,
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    ),
                    ...pendingList.map(
                      (link) => GuardianCard(
                        link: link,
                        isPatientView: true,
                        isActionLoading: _isActionLoading,
                        onAccept: () => _handleAccept(link.id),
                        onDecline: () => _handleDecline(link.id),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (activeList.isNotEmpty) ...[
                    SectionHeader(
                      title: l10n?.activeGuardiansTitle ?? 'Active Guardians',
                      icon: Icons.verified_user_outlined,
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    ),
                    ...activeList.map(
                      (link) => GuardianCard(
                        link: link,
                        isPatientView: true,
                        isActionLoading: _isActionLoading,
                        onRemove: () => _handleRevoke(link.id, true),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGuardianView(BuildContext context, AppLocalizations? l10n) {
    final patientsAsync = ref.watch(patientListProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(patientListProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        children: [
          PrimaryButton(
            buttonKey: const Key('connect_with_patient_button'),
            label: l10n?.connectWithPatient ?? 'Connect with a patient',
            icon: Icons.link_rounded,
            onPressed: () {
              context.push('/family/connect');
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          patientsAsync.when(
            loading: () => LoadingView(
              message: l10n?.loadingPatients ?? 'Loading connected patients...',
            ),
            error: (err, stack) => ErrorStateView(
              message: l10n?.failedToLoadPatients ??
                  'Could not load connected patients',
              onRetry: () => ref.read(patientListProvider.notifier).refresh(),
              retryButtonKey: const Key('family_retry_button'),
            ),
            data: (patients) {
              if (patients.isEmpty) {
                return EmptyStateView(
                  icon: Icons.elderly_rounded,
                  title: l10n?.noPatientsTitle ?? 'No patients connected',
                  message: l10n?.noPatientsDesc ??
                      'Connect with a patient using their invite code to monitor their health.',
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionHeader(
                    title: l10n?.familyTitleGuardian ?? 'My Patients',
                    icon: Icons.people_outline_rounded,
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  ),
                  ...patients.map(
                    (link) => GuardianCard(
                      link: link,
                      isPatientView: false,
                      isActionLoading: _isActionLoading,
                      onRemove: () => _handleRevoke(link.id, false),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
