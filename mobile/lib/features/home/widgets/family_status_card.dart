import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/medicine/notifications/notification_service.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class FamilyStatusCard extends ConsumerWidget {
  const FamilyStatusCard({super.key});

  void _openFamilyTab(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/family');
    } else {
      NotificationService.openFamilyTab();
    }
  }

  static String? _extractInitials(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return null;

    final words = trimmed
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return null;

    final asciiLead = RegExp(r'^[A-Za-z]');
    if (asciiLead.hasMatch(words.first)) {
      if (words.length >= 2 && asciiLead.hasMatch(words[1])) {
        return '${words[0].characters.first}${words[1].characters.first}'
            .toUpperCase();
      }
      return words.first.characters.first.toUpperCase();
    }

    return words.first.characters.first;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final guardiansAsync = ref.watch(guardianListProvider);

    return Column(
      key: const Key('home_family_status_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.familyStatusSectionTitle,
          icon: Icons.family_restroom_rounded,
          trailing: TextButton(
            key: const Key('home_family_see_all_button'),
            onPressed: () => _openFamilyTab(context),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    l10n.seeAll,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        guardiansAsync.when(
          loading: () => AppCard(
            child: LoadingView(
              key: const Key('home_family_status_loading'),
              message: l10n.loadingGuardians,
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
            ),
          ),
          error: (err, stack) => AppCard(
            child: ErrorStateView(
              key: const Key('home_family_status_error'),
              message: l10n.failedToLoadGuardians,
              retryButtonKey: const Key('home_family_status_retry_button'),
              onRetry: () => ref.read(guardianListProvider.notifier).refresh(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            ),
          ),
          data: (guardians) {
            final activeGuardians =
                guardians.where((g) => g.isActive).toList();
            final pendingGuardians =
                guardians.where((g) => g.isPending).toList();
            final visibleGuardians = [...activeGuardians, ...pendingGuardians];

            if (visibleGuardians.isEmpty) {
              return AppCard(
                child: EmptyStateView(
                  key: const Key('home_family_status_empty'),
                  icon: Icons.people_outline_rounded,
                  title: l10n.noGuardiansTitle,
                  message: l10n.noGuardiansDesc,
                  actionLabel: l10n.connectAGuardian,
                  actionIcon: Icons.person_add_outlined,
                  actionButtonKey: const Key('home_connect_guardian_button'),
                  onAction: () => _openFamilyTab(context),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                ),
              );
            }

            return AppCard(
              key: const Key('home_family_status_card'),
              onTap: () => _openFamilyTab(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < visibleGuardians.length; i++) ...[
                    _GuardianRow(
                      guardian: visibleGuardians[i],
                      initials: _extractInitials(visibleGuardians[i].name),
                      l10n: l10n,
                    ),
                    if (i < visibleGuardians.length - 1)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                        child: Divider(),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _GuardianRow extends StatelessWidget {
  final GuardianLinkItemModel guardian;
  final String? initials;
  final AppLocalizations l10n;

  const _GuardianRow({
    required this.guardian,
    required this.initials,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Container(
          width: AppSpacing.xxl + AppSpacing.sm,
          height: AppSpacing.xxl + AppSpacing.sm,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: initials != null
              ? Text(
                  initials!,
                  maxLines: 1,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                  ),
                )
              : Icon(
                  Icons.person_outline_rounded,
                  size: 20,
                  color: colorScheme.onPrimaryContainer,
                ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            guardian.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          fit: FlexFit.loose,
          child: StatusChip(
            label: guardian.isPending
                ? l10n.familyStatusPending
                : l10n.familyStatusActive,
            variant: guardian.isPending
                ? StatusChipVariant.warning
                : StatusChipVariant.success,
          ),
        ),
      ],
    );
  }
}
