import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/chat/data/action_card_prefill.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

class ActionConfirmationCard extends StatefulWidget {
  final TrackedPendingAction tracked;
  final String locale;
  final DateTime Function() clock;
  final VoidCallback onConfirm;
  final VoidCallback? onEdit;
  final VoidCallback onCancel;
  final VoidCallback? onExpired;

  const ActionConfirmationCard({
    super.key,
    required this.tracked,
    required this.locale,
    required this.clock,
    required this.onConfirm,
    this.onEdit,
    required this.onCancel,
    this.onExpired,
  });

  @override
  State<ActionConfirmationCard> createState() => _ActionConfirmationCardState();
}

class _ActionConfirmationCardState extends State<ActionConfirmationCard> {
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;
  bool _notifiedExpired = false;

  @override
  void initState() {
    super.initState();
    _syncCountdown();
  }

  @override
  void didUpdateWidget(covariant ActionConfirmationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracked.action.id != widget.tracked.action.id ||
        oldWidget.tracked.action.expiresAt != widget.tracked.action.expiresAt ||
        oldWidget.tracked.status != widget.tracked.status) {
      if (oldWidget.tracked.action.id != widget.tracked.action.id) {
        _notifiedExpired = false;
      }
      _syncCountdown();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    super.dispose();
  }

  Duration _computeRemainingFromClock() {
    final expiresUtc = widget.tracked.action.expiresAtUtc;
    if (expiresUtc == null) return Duration.zero;
    final diff = expiresUtc.difference(widget.clock().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  void _syncCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;

    if (widget.tracked.isTerminal ||
        widget.tracked.status != PendingActionUiStatus.pending) {
      _remaining = Duration.zero;
      return;
    }

    _remaining = _computeRemainingFromClock();
    if (_remaining == Duration.zero) {
      _handleLocalExpiry();
      return;
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final clockRemaining = _computeRemainingFromClock();
      final stepped = _remaining - const Duration(seconds: 1);
      final clampedStepped = stepped.isNegative ? Duration.zero : stepped;
      final next =
          clockRemaining < clampedStepped ? clockRemaining : clampedStepped;

      setState(() {
        _remaining = next;
      });

      if (next == Duration.zero) {
        _countdownTimer?.cancel();
        _countdownTimer = null;
        _handleLocalExpiry();
      }
    });
  }

  void _handleLocalExpiry() {
    if (_notifiedExpired) return;
    _notifiedExpired = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onExpired?.call();
      }
    });
  }

  String _formatTimeLeft(AppLocalizations l10n) {
    final totalSeconds = _remaining.inSeconds;
    if (totalSeconds <= 0) return '';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (minutes > 0) {
      return l10n.actionTimeLeftMinutesSeconds(
        localizeDigits('$minutes', widget.locale),
        localizeDigits(seconds.toString().padLeft(2, '0'), widget.locale),
      );
    }
    return l10n.actionTimeLeftSeconds(
      localizeDigits('$seconds', widget.locale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context) ??
        lookupAppLocalizations(Locale(widget.locale == 'en' ? 'en' : 'bn'));
    final theme = Theme.of(context);
    final colors = context.appColors;
    final action = widget.tracked.action;
    final status = widget.tracked.status;
    final errorKind = widget.tracked.errorKind;
    final isLocallyExpired = _remaining == Duration.zero &&
        action.expiresAtUtc != null &&
        status == PendingActionUiStatus.pending;
    final isEffectiveExpired =
        status == PendingActionUiStatus.expired || isLocallyExpired;
    final isTerminal = widget.tracked.isTerminal || isEffectiveExpired;
    final isBusy = widget.tracked.isBusy;
    final canAct = !isTerminal && !isBusy;

    final timeLeftText =
        (status == PendingActionUiStatus.pending && !isLocallyExpired)
            ? _formatTimeLeft(l10n)
            : '';

    final IconData headerIcon;
    final Color headerIconColor;
    switch (status) {
      case PendingActionUiStatus.confirmed:
        headerIcon = Icons.check_circle_outline_rounded;
        headerIconColor = colors.success;
        break;
      case PendingActionUiStatus.cancelled:
        headerIcon = Icons.cancel_outlined;
        headerIconColor = theme.colorScheme.onSurfaceVariant;
        break;
      case PendingActionUiStatus.expired:
        headerIcon = Icons.timer_off_outlined;
        headerIconColor = colors.warning;
        break;
      case PendingActionUiStatus.alreadyDone:
        headerIcon = Icons.info_outline_rounded;
        headerIconColor = colors.info;
        break;
      case PendingActionUiStatus.pending:
      case PendingActionUiStatus.confirming:
      case PendingActionUiStatus.cancelling:
        headerIcon = isLocallyExpired
            ? Icons.timer_off_outlined
            : Icons.fact_check_outlined;
        headerIconColor =
            isLocallyExpired ? colors.warning : theme.colorScheme.primary;
        break;
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackSecondaryButtons = textScale > 1.3;

    return Semantics(
      container: true,
      label: l10n.actionCardSemanticLabel(action.title),
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.xs,
          bottom: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              key: Key('action_confirmation_card_${action.id}'),
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: isTerminal
                    ? theme.colorScheme.surfaceContainerLow
                    : theme.colorScheme.surface,
                borderRadius: AppRadius.cardBorder,
                border: Border.all(
                  color: isTerminal
                      ? theme.colorScheme.outlineVariant
                      : theme.colorScheme.primary,
                  width: isTerminal ? 1.5 : 2.0,
                ),
                boxShadow: isTerminal
                    ? null
                    : [
                        BoxShadow(
                          color: theme.colorScheme.shadow.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(headerIcon, color: headerIconColor, size: 24),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          action.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (timeLeftText.isNotEmpty) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Container(
                          key: Key('action_card_time_left_${action.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                            vertical: AppSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: colors.infoContainer,
                            borderRadius: AppRadius.chipBorder,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: colors.onInfoContainer,
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                timeLeftText,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colors.onInfoContainer,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (action.fields.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.md),
                    for (var i = 0; i < action.fields.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      _FieldRow(
                        label: action.fields[i].label,
                        value: formatCardFieldValueForDisplay(
                          action.fields[i].label,
                          action.fields[i].value,
                          locale: widget.locale,
                        ),
                      ),
                    ],
                  ],
                  if (action.warnings.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    for (var i = 0; i < action.warnings.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.sm),
                      Semantics(
                        label:
                            '${l10n.actionWarningSemanticLabel}: ${action.warnings[i]}',
                        child: Container(
                          key: Key('action_card_warning_${action.id}_$i'),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: colors.infoContainer,
                            borderRadius: AppRadius.buttonBorder,
                            border: Border.all(
                              color: colors.info.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 20,
                                color: colors.onInfoContainer,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  action.warnings[i],
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onInfoContainer,
                                    fontWeight: FontWeight.w500,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                  if (isEffectiveExpired) ...[
                    const SizedBox(height: AppSpacing.md),
                    _StatusBanner(
                      bannerKey: Key('action_card_expired_banner_${action.id}'),
                      icon: Icons.timer_off_outlined,
                      message: l10n.actionStatusExpired,
                      backgroundColor: colors.warningContainer,
                      foregroundColor: colors.onWarningContainer,
                      borderColor: colors.warning,
                    ),
                  ] else if (status == PendingActionUiStatus.alreadyDone) ...[
                    const SizedBox(height: AppSpacing.md),
                    _StatusBanner(
                      bannerKey:
                          Key('action_card_already_done_banner_${action.id}'),
                      icon: Icons.info_outline_rounded,
                      message: l10n.actionStatusAlreadyDone,
                      backgroundColor: colors.infoContainer,
                      foregroundColor: colors.onInfoContainer,
                      borderColor: colors.info,
                    ),
                  ] else if (status == PendingActionUiStatus.confirmed) ...[
                    const SizedBox(height: AppSpacing.md),
                    _StatusBanner(
                      bannerKey:
                          Key('action_card_confirmed_banner_${action.id}'),
                      icon: Icons.check_circle_outline_rounded,
                      message: l10n.actionStatusConfirmed,
                      backgroundColor: colors.successContainer,
                      foregroundColor: colors.onSuccessContainer,
                      borderColor: colors.success,
                    ),
                  ] else if (status == PendingActionUiStatus.cancelled) ...[
                    const SizedBox(height: AppSpacing.md),
                    _StatusBanner(
                      bannerKey:
                          Key('action_card_cancelled_banner_${action.id}'),
                      icon: Icons.cancel_outlined,
                      message: l10n.actionStatusCancelled,
                      backgroundColor: theme.colorScheme.surfaceContainerHighest,
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                      borderColor: theme.colorScheme.outlineVariant,
                    ),
                  ] else if (errorKind == PendingActionErrorKind.failed) ...[
                    const SizedBox(height: AppSpacing.md),
                    _StatusBanner(
                      bannerKey: Key('action_card_error_banner_${action.id}'),
                      icon: Icons.error_outline_rounded,
                      message: l10n.actionErrorGeneric,
                      backgroundColor: theme.colorScheme.errorContainer,
                      foregroundColor: theme.colorScheme.onErrorContainer,
                      borderColor: theme.colorScheme.error,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Semantics(
                    button: true,
                    enabled: canAct,
                    label: l10n.actionConfirmSemanticLabel(action.title),
                    child: FilledButton(
                      key: Key('action_confirm_button_${action.id}'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                      ),
                      onPressed: canAct ? widget.onConfirm : null,
                      child: status == PendingActionUiStatus.confirming
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(l10n.actionConfirmingLabel),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.check_rounded, size: 22),
                                const SizedBox(width: AppSpacing.sm),
                                Text(l10n.actionConfirmButton),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (widget.onEdit != null)
                    stackSecondaryButtons
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _EditButton(
                                buttonKey:
                                    Key('action_edit_button_${action.id}'),
                                label: l10n.actionEditButton,
                                semanticLabel:
                                    l10n.actionEditSemanticLabel(action.title),
                                enabled: canAct,
                                onPressed: canAct ? widget.onEdit : null,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              _CancelButton(
                                buttonKey:
                                    Key('action_cancel_button_${action.id}'),
                                label: l10n.actionCancelButton,
                                cancellingLabel: l10n.actionCancellingLabel,
                                semanticLabel: l10n.actionCancelSemanticLabel(
                                  action.title,
                                ),
                                isCancelling:
                                    status == PendingActionUiStatus.cancelling,
                                enabled: canAct,
                                onPressed: canAct ? widget.onCancel : null,
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(
                                child: _EditButton(
                                  buttonKey:
                                      Key('action_edit_button_${action.id}'),
                                  label: l10n.actionEditButton,
                                  semanticLabel: l10n.actionEditSemanticLabel(
                                    action.title,
                                  ),
                                  enabled: canAct,
                                  onPressed: canAct ? widget.onEdit : null,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: _CancelButton(
                                  buttonKey:
                                      Key('action_cancel_button_${action.id}'),
                                  label: l10n.actionCancelButton,
                                  cancellingLabel: l10n.actionCancellingLabel,
                                  semanticLabel: l10n.actionCancelSemanticLabel(
                                    action.title,
                                  ),
                                  isCancelling: status ==
                                      PendingActionUiStatus.cancelling,
                                  enabled: canAct,
                                  onPressed: canAct ? widget.onCancel : null,
                                ),
                              ),
                            ],
                          )
                  else
                    _CancelButton(
                      buttonKey: Key('action_cancel_button_${action.id}'),
                      label: l10n.actionCancelButton,
                      cancellingLabel: l10n.actionCancellingLabel,
                      semanticLabel:
                          l10n.actionCancelSemanticLabel(action.title),
                      isCancelling:
                          status == PendingActionUiStatus.cancelling,
                      enabled: canAct,
                      onPressed: canAct ? widget.onCancel : null,
                    ),
                ],
              ),
            ),
            if (!isTerminal) ...[
              const SizedBox(height: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Text(
                  l10n.actionYesNoHint,
                  key: Key('action_yes_no_hint_${action.id}'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  final String label;
  final String value;

  const _FieldRow({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            '$label:',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 3,
          child: Text(
            value,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final Key bannerKey;
  final IconData icon;
  final String message;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;

  const _StatusBanner({
    required this.bannerKey,
    required this.icon,
    required this.message,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        key: bannerKey,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: AppRadius.buttonBorder,
          border: Border.all(color: borderColor.withValues(alpha: 0.6)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: foregroundColor),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final String semanticLabel;
  final bool enabled;
  final VoidCallback? onPressed;

  const _EditButton({
    required this.buttonKey,
    required this.label,
    required this.semanticLabel,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: OutlinedButton.icon(
        key: buttonKey,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.edit_outlined, size: 20),
        label: Text(label),
      ),
    );
  }
}

class _CancelButton extends StatelessWidget {
  final Key buttonKey;
  final String label;
  final String cancellingLabel;
  final String semanticLabel;
  final bool isCancelling;
  final bool enabled;
  final VoidCallback? onPressed;

  const _CancelButton({
    required this.buttonKey,
    required this.label,
    required this.cancellingLabel,
    required this.semanticLabel,
    required this.isCancelling,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel,
      child: OutlinedButton(
        key: buttonKey,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 52),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
        ),
        onPressed: onPressed,
        child: isCancelling
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(cancellingLabel),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.close_rounded, size: 20),
                  const SizedBox(width: AppSpacing.sm),
                  Text(label),
                ],
              ),
      ),
    );
  }
}
