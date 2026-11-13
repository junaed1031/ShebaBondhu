import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/family/data/guardian_models.dart';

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isPending = link.isPending;

    final statusText = isPending
        ? (l10n?.familyStatusPending ?? 'Pending')
        : (l10n?.familyStatusActive ?? 'Active');

    final statusColor = isPending ? Colors.orange.shade800 : Colors.green.shade700;
    final statusBgColor = isPending
        ? Colors.orange.shade50
        : Colors.green.shade50;

    return Card(
      key: Key('guardian_card_${link.id}'),
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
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
                  radius: 24,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    isPatientView ? Icons.person_rounded : Icons.elderly_rounded,
                    size: 28,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        link.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: statusColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          statusText,
                          key: Key('status_chip_${link.id}'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isPending && onRemove != null)
                  IconButton(
                    key: Key('remove_button_${link.id}'),
                    icon: const Icon(Icons.delete_outline_rounded),
                    color: theme.colorScheme.error,
                    tooltip: l10n?.remove ?? 'Remove',
                    onPressed: isActionLoading
                        ? null
                        : () => _confirmRemove(context, l10n),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                  ),
              ],
            ),
            if (isPending && isPatientView) ...[
              const SizedBox(height: 14),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: Key('decline_button_${link.id}'),
                      onPressed: isActionLoading ? null : onDecline,
                      icon: const Icon(Icons.close_rounded, size: 20),
                      label: Text(l10n?.decline ?? 'Decline'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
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
              const SizedBox(height: 10),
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
                    foregroundColor: theme.colorScheme.error,
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _confirmRemove(BuildContext context, AppLocalizations? l10n) {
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
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            key: const Key('remove_dialog_cancel_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n?.cancel ?? 'Cancel'),
          ),
          FilledButton(
            key: const Key('remove_dialog_confirm_button'),
            onPressed: () {
              Navigator.of(ctx).pop(true);
              onRemove?.call();
            },
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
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

  String _formatExpiry(String isoTimestamp) {
    final dt = DateTime.tryParse(isoTimestamp)?.toLocal();
    if (dt == null) return isoTimestamp;
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final expiryFormatted = _formatExpiry(inviteCode.expiresAt);

    return Card(
      key: const Key('guardian_invite_card'),
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.25),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.vpn_key_rounded,
                  color: theme.colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n?.inviteCardTitle ?? 'Guardian Invite Code',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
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
            const SizedBox(height: 8),
            Text(
              l10n?.inviteCardSubtitle ??
                  'Share this code with your family member or guardian to connect.',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            // Code presentation container
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              child: Center(
                child: SelectableText(
                  inviteCode.code,
                  key: const Key('invite_code_display'),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4.0,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n?.codeExpiresAt(expiryFormatted) ??
                        'Expires: $expiryFormatted',
                    key: const Key('invite_code_expiry_display'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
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
                    label: Text(
                      l10n?.copyCode ?? 'Copy Code',
                      style: const TextStyle(fontSize: 15),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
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
                    label: Text(
                      l10n?.shareCode ?? 'Share Code',
                      style: const TextStyle(fontSize: 15),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 50),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

