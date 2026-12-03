import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/family/widgets/guardian_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class InviteScreen extends ConsumerStatefulWidget {
  const InviteScreen({super.key});

  @override
  ConsumerState<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends ConsumerState<InviteScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(inviteCodeProvider);
      if (state.inviteCode == null && !state.isLoading) {
        ref.read(inviteCodeProvider.notifier).generateCode();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final inviteState = ref.watch(inviteCodeProvider);

    return Scaffold(
      appBar: AppTopBar(
        title: l10n?.inviteCardTitle ?? 'Guardian Invite Code',
        showProfileButton: false,
      ),
      body: SafeArea(
        child: Builder(
          builder: (context) {
            if (inviteState.isLoading) {
              return LoadingView(
                message: l10n?.generatingCode ?? 'Generating code...',
              );
            }

            if (inviteState.errorMessage != null) {
              return ErrorStateView(
                message: inviteState.errorMessage!,
                onRetry: () {
                  ref.read(inviteCodeProvider.notifier).generateCode();
                },
                retryButtonKey: const Key('invite_screen_retry_button'),
              );
            }

            final code = inviteState.inviteCode;
            if (code != null) {
              final steps = [
                l10n?.inviteStep1 ??
                    'Share this 8-character code with your family member or guardian.',
                l10n?.inviteStep2 ??
                    'Ask them to open ShebaBondhu, go to Family, and enter the code.',
                l10n?.inviteStep3 ??
                    'Approve their connection request when it appears in your Family tab.',
              ];

              return SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InviteCard(inviteCode: code),
                    const SizedBox(height: AppSpacing.lg),
                    AppCard(
                      title: l10n?.inviteStepsTitle ?? 'How to connect',
                      icon: Icons.format_list_numbered_rounded,
                      child: Column(
                        children: [
                          for (var i = 0; i < steps.length; i++) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.md),
                            _InviteStepRow(
                              stepNumber: i + 1,
                              text: steps[i],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    OutlinedButton.icon(
                      key: const Key('invite_generate_new_button'),
                      onPressed: () {
                        ref.read(inviteCodeProvider.notifier).generateCode();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        l10n?.generateNewCode ?? 'Generate new code',
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ],
                ),
              );
            }

            return EmptyStateView(
              icon: Icons.vpn_key_rounded,
              title: l10n?.inviteCardTitle ?? 'Guardian Invite Code',
              message: l10n?.inviteCardSubtitle ??
                  'Share this code with your family member or guardian to connect.',
              actionLabel: l10n?.inviteGuardian ?? 'Invite a guardian',
              actionIcon: Icons.vpn_key_rounded,
              onAction: () {
                ref.read(inviteCodeProvider.notifier).generateCode();
              },
            );
          },
        ),
      ),
    );
  }
}

class _InviteStepRow extends StatelessWidget {
  final int stepNumber;
  final String text;

  const _InviteStepRow({
    required this.stepNumber,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: theme.colorScheme.primaryContainer,
          child: Text(
            '$stepNumber',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      ],
    );
  }
}
