import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/appointment_status_chip.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class AppointmentDetailScreen extends ConsumerStatefulWidget {
  final String appointmentId;

  const AppointmentDetailScreen({
    super.key,
    required this.appointmentId,
  });

  @override
  ConsumerState<AppointmentDetailScreen> createState() =>
      _AppointmentDetailScreenState();
}

class _AppointmentDetailScreenState
    extends ConsumerState<AppointmentDetailScreen> {
  bool _updatingSummary = false;
  bool _cancelling = false;

  bool _isNotFoundError(Object error) {
    if (error is ApiException) {
      return error.statusCode == 404 || error.code == 'NOT_FOUND';
    }
    return false;
  }

  Future<void> _toggleSummaryPermission(
    AppointmentModel appt,
    bool nextValue,
    AppLocalizations l10n,
  ) async {
    if (_updatingSummary || !appt.isOpen) return;
    setState(() {
      _updatingSummary = true;
    });
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .updateSummaryPermission(
            appt.id,
            allowSummary: nextValue,
          );
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentSummaryPermissionUpdated)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentSummaryPermissionError)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _updatingSummary = false;
        });
      }
    }
  }

  Future<void> _confirmAndCancel(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_cancelling || !appt.isOpen) return;

    final reason = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => _CancelAppointmentDialog(l10n: l10n),
    );
    if (reason == null || !mounted) {
      return;
    }

    setState(() {
      _cancelling = true;
    });
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .cancelAppointment(
            appt.id,
            reason: reason.trim().isEmpty ? null : reason.trim(),
          );
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentCancelSuccess)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentCancelError)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _cancelling = false;
        });
      }
    }
  }

  List<_TimelineStep> _buildTimeline(
    AppointmentModel appt,
    AppLocalizations l10n,
    String locale,
  ) {
    final createdText = formatScheduledDateTime(appt.createdAt, locale: locale);
    final updatedText = formatScheduledDateTime(appt.updatedAt, locale: locale);
    final scheduledText =
        formatScheduledDateTime(appt.scheduledAt, locale: locale);

    final steps = <_TimelineStep>[
      _TimelineStep(
        label: l10n.appointmentTimelineRequested,
        subtitle: createdText,
        state: _TimelineStepState.done,
      ),
    ];

    switch (appt.status) {
      case 'requested':
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineWaiting,
            state: _TimelineStepState.current,
          ),
        );
        break;
      case 'confirmed':
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineConfirmed,
            subtitle: scheduledText ?? updatedText,
            state: _TimelineStepState.done,
          ),
        );
        break;
      case 'completed':
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineConfirmed,
            subtitle: scheduledText,
            state: _TimelineStepState.done,
          ),
        );
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineCompleted,
            subtitle: updatedText,
            state: _TimelineStepState.done,
          ),
        );
        break;
      case 'rejected':
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineRejected,
            subtitle: updatedText,
            state: _TimelineStepState.danger,
          ),
        );
        break;
      case 'cancelled':
        if (appt.scheduledAt != null) {
          steps.add(
            _TimelineStep(
              label: l10n.appointmentTimelineConfirmed,
              subtitle: scheduledText,
              state: _TimelineStepState.done,
            ),
          );
        }
        final cancelLabel = appt.cancelledBy == 'patient'
            ? l10n.appointmentTimelineCancelledByPatient
            : (appt.cancelledBy == 'doctor'
                ? l10n.appointmentTimelineCancelledByDoctor
                : l10n.appointmentTimelineCancelled);
        steps.add(
          _TimelineStep(
            label: cancelLabel,
            subtitle: updatedText,
            state: _TimelineStepState.neutral,
          ),
        );
        break;
      case 'expired':
        steps.add(
          _TimelineStep(
            label: l10n.appointmentTimelineExpired,
            subtitle: formatAppointmentDate(appt.preferredDate, locale: locale),
            state: _TimelineStepState.neutral,
          ),
        );
        break;
    }

    return steps;
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;
    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
    final detailAsync =
        ref.watch(appointmentDetailProvider(widget.appointmentId));

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.appointmentDetailTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => LoadingView(
            key: const Key('appointment_detail_loading'),
            message: l10n.appointmentDetailLoading,
          ),
          error: (error, _) => ErrorStateView(
            key: const Key('appointment_detail_error'),
            message: _isNotFoundError(error)
                ? l10n.appointmentDetailNotFound
                : l10n.appointmentDetailLoadError,
            retryLabel: l10n.retry,
            retryButtonKey: const Key('appointment_detail_retry_button'),
            onRetry: () => ref.invalidate(
              appointmentDetailProvider(widget.appointmentId),
            ),
          ),
          data: (appt) {
            final specialtyLabel = resolveSpecialtyDisplayName(
              specialtyId: appt.specialty,
              specialtyName: appt.specialtyName,
              locale: locale,
              catalog: specialties,
            );
            final scheduledFormatted =
                formatScheduledDateTime(appt.scheduledAt, locale: locale);
            final preferredDateFormatted =
                formatAppointmentDate(appt.preferredDate, locale: locale);
            final preferredTimeFormatted = formatPreferredTimeLabel(
              appt.preferredTime,
              l10n: l10n,
              locale: locale,
            );
            final timeline = _buildTimeline(appt, l10n, locale);

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header card
                      AppCard(
                        key: const Key('appointment_detail_header_card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        appt.doctorName,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (specialtyLabel != null) ...[
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          specialtyLabel,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                AppointmentStatusChip(status: appt.status),
                              ],
                            ),
                            if (scheduledFormatted != null &&
                                (appt.status == 'confirmed' ||
                                    appt.status == 'completed')) ...[
                              const SizedBox(height: AppSpacing.lg),
                              Container(
                                key: const Key(
                                  'appointment_detail_scheduled_time_box',
                                ),
                                width: double.infinity,
                                padding: const EdgeInsets.all(AppSpacing.md),
                                decoration: BoxDecoration(
                                  color: appColors.successContainer,
                                  borderRadius: AppRadius.buttonBorder,
                                  border: Border.all(
                                    color:
                                        appColors.success.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.event_available_rounded,
                                      color: appColors.onSuccessContainer,
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            l10n.appointmentScheduledTimeLabel,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color:
                                                  appColors.onSuccessContainer,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: AppSpacing.xs),
                                          Text(
                                            scheduledFormatted,
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              color:
                                                  appColors.onSuccessContainer,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Status timeline
                      SectionHeader(
                        title: l10n.appointmentTimelineTitle,
                        icon: Icons.timeline_rounded,
                      ),
                      AppCard(
                        key: const Key('appointment_detail_timeline_card'),
                        child: Column(
                          children: [
                            for (var i = 0; i < timeline.length; i++)
                              _TimelineRow(
                                step: timeline[i],
                                isLast: i == timeline.length - 1,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Preferred date, time & reason
                      AppCard(
                        key: const Key('appointment_detail_info_card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _InfoRow(
                              icon: Icons.calendar_today_outlined,
                              label: l10n.appointmentPreferredDateValueLabel,
                              value: preferredDateFormatted,
                            ),
                            const Divider(height: AppSpacing.lg),
                            _InfoRow(
                              icon: Icons.access_time_rounded,
                              label: l10n.appointmentPreferredTimeValueLabel,
                              value: preferredTimeFormatted,
                            ),
                            const Divider(height: AppSpacing.lg),
                            _InfoRow(
                              icon: Icons.notes_rounded,
                              label: l10n.appointmentReasonSectionTitle,
                              value: appt.reason,
                            ),
                            if (appt.statusReason != null) ...[
                              const Divider(height: AppSpacing.lg),
                              _InfoRow(
                                icon: Icons.info_outline_rounded,
                                label: l10n.appointmentStatusNoteLabel,
                                value: appt.statusReason!,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      // Summary sharing toggle
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SwitchListTile(
                              key: const Key(
                                'appointment_detail_summary_switch',
                              ),
                              value: appt.allowSummary,
                              onChanged: (appt.isOpen && !_updatingSummary)
                                  ? (val) => _toggleSummaryPermission(
                                        appt,
                                        val,
                                        l10n,
                                      )
                                  : null,
                              title: Text(
                                l10n.appointmentSummaryAccessStatus(
                                  appt.allowSummary
                                      ? l10n.appointmentSummaryStateOn
                                      : l10n.appointmentSummaryStateOff,
                                ),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.xs,
                                ),
                                child: Text(
                                  appt.isOpen
                                      ? l10n.appointmentShareSummarySubtitle
                                      : l10n.appointmentSummaryPermissionLocked,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                            if (appt.summaryLastViewedAt != null)
                              Builder(
                                builder: (context) {
                                  final lastViewedText =
                                      formatScheduledDateTime(
                                    appt.summaryLastViewedAt,
                                    locale: locale,
                                  );
                                  if (lastViewedText == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpacing.lg,
                                      0,
                                      AppSpacing.lg,
                                      AppSpacing.md,
                                    ),
                                    child: Row(
                                      key: const Key(
                                        'appointment_detail_summary_last_viewed',
                                      ),
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(top: 2),
                                          child: Icon(
                                            Icons.visibility_outlined,
                                            size: 18,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Expanded(
                                          child: Text(
                                            l10n.appointmentSummaryLastViewed(
                                              lastViewedText,
                                            ),
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                              color: colorScheme.onSurface,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            if (_updatingSummary)
                              const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.xs,
                                ),
                                child: LinearProgressIndicator(),
                              ),
                          ],
                        ),
                      ),

                      if (appt.isOpen) ...[
                        const SizedBox(height: AppSpacing.xl),
                        SizedBox(
                          height: 56,
                          child: OutlinedButton.icon(
                            key: const Key('appointment_detail_cancel_button'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colorScheme.error,
                              side: BorderSide(color: colorScheme.error),
                            ),
                            onPressed: _cancelling
                                ? null
                                : () => _confirmAndCancel(appt, l10n),
                            icon: _cancelling
                                ? SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colorScheme.error,
                                    ),
                                  )
                                : const Icon(Icons.cancel_outlined),
                            label: Text(l10n.appointmentCancelButton),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Icon(icon, size: 20, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                value,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _TimelineStepState { done, current, danger, neutral }

class _TimelineStep {
  final String label;
  final String? subtitle;
  final _TimelineStepState state;

  const _TimelineStep({
    required this.label,
    this.subtitle,
    required this.state,
  });
}

class _TimelineRow extends StatelessWidget {
  final _TimelineStep step;
  final bool isLast;

  const _TimelineRow({
    required this.step,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final colorScheme = theme.colorScheme;

    final Color dotColor;
    final IconData dotIcon;
    switch (step.state) {
      case _TimelineStepState.done:
        dotColor = colors.success;
        dotIcon = Icons.check_rounded;
        break;
      case _TimelineStepState.current:
        dotColor = colors.warning;
        dotIcon = Icons.schedule_rounded;
        break;
      case _TimelineStepState.danger:
        dotColor = colorScheme.error;
        dotIcon = Icons.close_rounded;
        break;
      case _TimelineStepState.neutral:
        dotColor = colorScheme.outline;
        dotIcon = Icons.circle_outlined;
        break;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: dotColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(color: dotColor, width: 1.5),
                ),
                child: Icon(dotIcon, size: 16, color: dotColor),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    color: colorScheme.outlineVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                top: 2,
                bottom: isLast ? 0 : AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (step.subtitle != null &&
                      step.subtitle!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      step.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CancelAppointmentDialog extends StatefulWidget {
  final AppLocalizations l10n;

  const _CancelAppointmentDialog({required this.l10n});

  @override
  State<_CancelAppointmentDialog> createState() =>
      _CancelAppointmentDialogState();
}

class _CancelAppointmentDialogState extends State<_CancelAppointmentDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.appointmentCancelDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.appointmentCancelDialogMessage),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('appointment_cancel_reason_field'),
            controller: _reasonController,
            maxLength: kMaxAppointmentReasonLength,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: l10n.appointmentCancelReasonLabel,
              hintText: l10n.appointmentCancelReasonHint,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('appointment_cancel_dialog_keep'),
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.appointmentCancelKeepButton),
        ),
        FilledButton(
          key: const Key('appointment_cancel_dialog_confirm'),
          onPressed: () => Navigator.of(context).pop(_reasonController.text),
          child: Text(l10n.appointmentCancelConfirmButton),
        ),
      ],
    );
  }
}
