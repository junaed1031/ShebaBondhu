import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/family/widgets/guardian_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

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
    final resolvedL10n =
        l10n ?? lookupAppLocalizations(const Locale('bn'));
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
    final guardiansAsync = ref.watch(guardianListProvider);
    final inviteState = ref.watch(inviteCodeProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(guardianListProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        children: [
          // Invite card or invite button
          if (inviteState.inviteCode != null) ...[
            InviteCard(
              inviteCode: inviteState.inviteCode!,
              onDismiss: () => ref.read(inviteCodeProvider.notifier).clear(),
              onGenerateNew: () => _handleInviteClick(),
              isLoading: inviteState.isLoading,
            ),
            const SizedBox(height: 20),
          ] else ...[
            FilledButton.icon(
              key: const Key('invite_guardian_button'),
              onPressed: inviteState.isLoading ? null : _handleInviteClick,
              icon: inviteState.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.person_add_rounded, size: 22),
              label: Text(
                inviteState.isLoading
                    ? (l10n?.generatingCode ?? 'Generating code...')
                    : (l10n?.inviteGuardian ?? 'Invite a guardian'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          guardiansAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48.0),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, stack) => _buildErrorView(
              context,
              l10n,
              err.toString(),
              () => ref.read(guardianListProvider.notifier).refresh(),
            ),
            data: (guardians) {
              if (guardians.isEmpty) {
                return _buildEmptyState(
                  context,
                  l10n?.noGuardiansTitle ?? 'No guardians connected',
                  l10n?.noGuardiansDesc ??
                      'Invite a family member or caregiver to monitor your health and receive alerts.',
                  Icons.family_restroom_rounded,
                );
              }

              final pendingList =
                  guardians.where((g) => g.isPending).toList();
              final activeList =
                  guardians.where((g) => g.isActive).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (pendingList.isNotEmpty) ...[
                    Text(
                      l10n?.pendingRequestsTitle ?? 'Pending Requests',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: Colors.orange.shade900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...pendingList.map(
                      (link) => GuardianCard(
                        link: link,
                        isPatientView: true,
                        isActionLoading: _isActionLoading,
                        onAccept: () => _handleAccept(link.id),
                        onDecline: () => _handleDecline(link.id),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (activeList.isNotEmpty) ...[
                    Text(
                      l10n?.activeGuardiansTitle ?? 'Active Guardians',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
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
    final theme = Theme.of(context);
    final patientsAsync = ref.watch(patientListProvider);

    return RefreshIndicator(
      onRefresh: () async {
        await ref.read(patientListProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
        children: [
          FilledButton.icon(
            key: const Key('connect_with_patient_button'),
            onPressed: () {
              context.push('/family/connect');
            },
            icon: const Icon(Icons.link_rounded, size: 22),
            label: Text(
              l10n?.connectWithPatient ?? 'Connect with a patient',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 24),
          patientsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48.0),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, stack) => _buildErrorView(
              context,
              l10n,
              l10n?.failedToLoadPatients ?? 'Could not load connected patients',
              () => ref.read(patientListProvider.notifier).refresh(),
            ),
            data: (patients) {
              if (patients.isEmpty) {
                return _buildEmptyState(
                  context,
                  l10n?.noPatientsTitle ?? 'No patients connected',
                  l10n?.noPatientsDesc ??
                      'Connect with a patient using their invite code to monitor their health.',
                  Icons.elderly_rounded,
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n?.familyTitleGuardian ?? 'My Patients',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 8),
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

  Widget _buildEmptyState(
    BuildContext context,
    String title,
    String description,
    IconData icon,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 16.0),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 54,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(
    BuildContext context,
    AppLocalizations? l10n,
    String message,
    VoidCallback onRetry,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48.0, horizontal: 16.0),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 54,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('family_retry_button'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n?.retry ?? 'Retry'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(120, 48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

