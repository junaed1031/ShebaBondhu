import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class GuardianCard extends StatelessWidget {
  final GuardianLinkItemModel link;
  final bool isPatientView;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onRemove;
  final bool isActionLoading;

  const GuardianCard({
    super.key,
    required this.link,
    required this.isPatientView,
    this.onAccept,
    this.onDecline,
    this.onRemove,
    this.isActionLoading = false,
  });

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts[0].substring(0, 1)}${parts[1].substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final l10n = AppLocalizations.of(context);
    final isPending = link.isPending;

    final statusText = isPending
        ? (l10n?.familyStatusPending ?? 'Pending')
        : (l10n?.familyStatusActive ?? 'Active');

    return AppCard(
      key: Key('guardian_card_${link.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  _initials(link.name),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      link.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    KeyedSubtree(
                      key: Key('status_chip_${link.id}'),
                      child: StatusChip(
                        label: statusText,
                        variant: isPending
                            ? StatusChipVariant.warning
                            : StatusChipVariant.success,
                        icon: isPending
                            ? Icons.schedule_rounded
                            : Icons.check_circle_outline_rounded,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isPending) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                StatusChip(
                  label: l10n?.familyPermissionMedicines ?? 'Medicines',
                  variant: StatusChipVariant.neutral,
                  icon: Icons.medication_outlined,
                ),
                StatusChip(
                  label: l10n?.familyPermissionVitals ?? 'Vitals',
                  variant: StatusChipVariant.neutral,
                  icon: Icons.monitor_heart_outlined,
                ),
                StatusChip(
                  label: l10n?.familyPermissionAlerts ?? 'Emergency alerts',
                  variant: StatusChipVariant.neutral,
                  icon: Icons.notifications_active_outlined,
                ),
              ],
            ),
          ],
          if (!isPending && onRemove != null) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: Key('remove_button_${link.id}'),
                onPressed: isActionLoading
                    ? null
                    : () => _confirmRemove(context, l10n),
                icon: const Icon(Icons.person_remove_outlined, size: 20),
                label: Text(l10n?.remove ?? 'Remove'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: appColors.danger,
                  side: BorderSide(
                    color: appColors.danger.withValues(alpha: 0.4),
                  ),
                  minimumSize: const Size(0, 48),
                ),
              ),
            ),
          ],
          if (isPending && isPatientView) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: Key('decline_button_${link.id}'),
                    onPressed: isActionLoading ? null : onDecline,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    label: Text(l10n?.decline ?? 'Decline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: appColors.danger,
                      side: BorderSide(
                        color: appColors.danger.withValues(alpha: 0.4),
                      ),
                      minimumSize: const Size(0, 48),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: FilledButton.icon(
                    key: Key('accept_button_${link.id}'),
                    onPressed: isActionLoading ? null : onAccept,
                    icon: const Icon(Icons.check_rounded, size: 20),
                    label: Text(l10n?.accept ?? 'Accept'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (!isPatientView && isPending && onRemove != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: Key('cancel_request_button_${link.id}'),
                onPressed: isActionLoading
                    ? null
                    : () => _confirmRemove(context, l10n),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: Text(l10n?.cancel ?? 'Cancel'),
                style: TextButton.styleFrom(
                  foregroundColor: appColors.danger,
                  minimumSize: const Size(48, 48),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _confirmRemove(BuildContext context, AppLocalizations? l10n) {
    final theme = Theme.of(context);
    final appColors = context.appColors;

    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isPatientView
              ? (l10n?.removeGuardianTitle ?? 'Remove Guardian')
              : (l10n?.removePatientTitle ?? 'Remove Patient'),
        ),
        content: Text(
          isPatientView
              ? (l10n?.removeGuardianConfirm(link.name) ??
                  'Are you sure you want to remove ${link.name}?')
              : (l10n?.removePatientConfirm(link.name) ??
                  'Are you sure you want to disconnect from ${link.name}?'),
          style: theme.textTheme.bodyLarge,
        ),
        actions: [
          TextButton(
            key: const Key('remove_dialog_cancel_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
            ),
            child: Text(l10n?.cancel ?? 'Cancel'),
          ),
          FilledButton(
            key: const Key('remove_dialog_confirm_button'),
            onPressed: () {
              Navigator.of(ctx).pop(true);
              onRemove?.call();
            },
            style: FilledButton.styleFrom(
              backgroundColor: appColors.danger,
              foregroundColor: appColors.onDanger,
              minimumSize: const Size(80, 48),
            ),
            child: Text(l10n?.remove ?? 'Remove'),
          ),
        ],
      ),
    );
  }
}

class InviteCard extends StatelessWidget {
  final InviteCodeModel inviteCode;
  final VoidCallback? onDismiss;
  final VoidCallback? onGenerateNew;
  final bool isLoading;

  const InviteCard({
    super.key,
    required this.inviteCode,
    this.onDismiss,
    this.onGenerateNew,
    this.isLoading = false,
  });

  String _formatExpiry(String isoTimestamp, {required String locale}) {
    final dt = DateTime.tryParse(isoTimestamp)?.toLocal();
    if (dt == null) return isoTimestamp;
    return formatDateTime(dt, locale: locale);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final hasExpiry = inviteCode.expiresAt.trim().isNotEmpty;
    final expiryFormatted =
        hasExpiry ? _formatExpiry(inviteCode.expiresAt, locale: locale) : '';

    return AppCard(
      key: const Key('guardian_invite_card'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      borderColor: theme.colorScheme.primary.withValues(alpha: 0.35),
      backgroundColor:
          theme.colorScheme.primaryContainer.withValues(alpha: 0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.vpn_key_rounded,
                color: theme.colorScheme.primary,
                size: 26,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n?.inviteCardTitle ?? 'Guardian Invite Code',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  key: const Key('invite_card_dismiss_button'),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: onDismiss,
                  tooltip: l10n?.dismiss ?? 'Dismiss',
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            l10n?.inviteCardSubtitle ??
                'Share this code with your family member or guardian to connect.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadius.buttonBorder,
              border: Border.all(
                color: theme.colorScheme.outlineVariant,
              ),
            ),
            child: Center(
              child: SelectableText(
                inviteCode.code,
                key: const Key('invite_code_display'),
                style: theme.textTheme.metric.copyWith(
                  letterSpacing: 6.0,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
          if (hasExpiry) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Flexible(
                  child: Text(
                    l10n?.codeExpiresAt(expiryFormatted) ??
                        'Expires: $expiryFormatted',
                    key: const Key('invite_code_expiry_display'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('invite_card_copy_button'),
                  onPressed: () async {
                    try {
                      await Clipboard.setData(
                        ClipboardData(text: inviteCode.code),
                      );
                    } catch (e) {
                      debugPrint('Clipboard setData notice: $e');
                    }
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            l10n?.codeCopied ??
                                'Invite code copied to clipboard',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  label: Text(l10n?.copyCode ?? 'Copy Code'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('invite_card_share_button'),
                  onPressed: () {
                    final message = l10n?.shareMessage(inviteCode.code) ??
                        'Use this invite code to connect with me on ShebaBondhu: ${inviteCode.code}. It expires in 48 hours.';
                    final subject = l10n?.shareSubject ??
                        'ShebaBondhu Guardian Invite Code';
                    SharePlus.instance.share(
                      ShareParams(
                        text: message,
                        subject: subject,
                      ),
                    );
                  },
                  icon: const Icon(Icons.share_rounded, size: 20),
                  label: Text(l10n?.shareCode ?? 'Share Code'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
