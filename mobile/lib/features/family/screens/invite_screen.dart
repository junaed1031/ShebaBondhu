import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/family/widgets/guardian_card.dart';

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
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final inviteState = ref.watch(inviteCodeProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.inviteCardTitle ?? 'Guardian Invite Code'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Builder(
            builder: (context) {
              if (inviteState.isLoading) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        l10n?.generatingCode ?? 'Generating code...',
                        style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                      ),
                    ],
                  ),
                );
              }

              if (inviteState.errorMessage != null) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 56,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        inviteState.errorMessage!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        key: const Key('invite_screen_retry_button'),
                        onPressed: () {
                          ref.read(inviteCodeProvider.notifier).generateCode();
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(l10n?.retry ?? 'Retry'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(120, 48),
                        ),
                      ),
                    ],
                  ),
                );
              }

              final code = inviteState.inviteCode;
              if (code != null) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InviteCard(inviteCode: code),
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        key: const Key('invite_generate_new_button'),
                        onPressed: () {
                          ref.read(inviteCodeProvider.notifier).generateCode();
                        },
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(
                          l10n?.generateNewCode ?? 'Generate new code',
                          style: const TextStyle(fontSize: 16),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 52),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return Center(
                child: FilledButton.icon(
                  onPressed: () {
                    ref.read(inviteCodeProvider.notifier).generateCode();
                  },
                  icon: const Icon(Icons.vpn_key_rounded),
                  label: Text(l10n?.inviteGuardian ?? 'Invite a guardian'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(180, 50),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

