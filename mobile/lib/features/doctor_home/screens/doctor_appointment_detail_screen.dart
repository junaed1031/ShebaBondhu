import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/appointment_status_chip.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_status_banner.dart';
import 'package:sheba_bondhu/features/doctor/widgets/prescription_status_chip.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/write_prescription_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/confirm_appointment_dialog.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/reject_appointment_dialog.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';
import 'package:sheba_bondhu/features/pdf/providers/pdf_provider.dart';
import 'package:sheba_bondhu/features/pdf/screens/pdf_preview_screen.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class DoctorAppointmentDetailScreen extends ConsumerStatefulWidget {
  final String appointmentId;

  const DoctorAppointmentDetailScreen({
    super.key,
    required this.appointmentId,
  });

  @override
  ConsumerState<DoctorAppointmentDetailScreen> createState() =>
      _DoctorAppointmentDetailScreenState();
}

class _DoctorAppointmentDetailScreenState
    extends ConsumerState<DoctorAppointmentDetailScreen> {
  bool _isActing = false;
  bool _loadingSummary = false;
  String? _summaryError;

  bool _isNotFoundError(Object error) {
    if (error is ApiException) {
      return error.statusCode == 404 || error.code == 'NOT_FOUND';
    }
    return false;
  }

  Future<void> _openPatientSummary(
    AppointmentModel appt,
    AppLocalizations l10n,
    bool isApproved,
  ) async {
    if (_loadingSummary ||
        !canDoctorViewPatientSummary(
          appointment: appt,
          isDoctorApproved: isApproved,
        )) {
      return;
    }
    setState(() {
      _loadingSummary = true;
      _summaryError = null;
    });
    final language = l10n.localeName.toLowerCase().startsWith('bn') ? 'bn' : 'en';
    try {
      final doc = await ref
          .read(pdfRepositoryProvider)
          .getAppointmentSummaryPdf(
            appt.id,
            language: language,
          );
      if (!mounted) return;
      setState(() => _loadingSummary = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PdfPreviewScreen(
            document: doc,
            title: l10n.doctorPatientSummaryButton,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final friendly = mapPdfError(e, l10n);
      setState(() {
        _loadingSummary = false;
        _summaryError = friendly;
      });
      if (e is ApiException &&
          (e.code == 'SUMMARY_NOT_ALLOWED' ||
              e.code == 'APPOINTMENT_NOT_CONFIRMED')) {
        ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      }
    }
  }

  Future<void> _confirmAppointment(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_isActing) return;
    final clock = ref.read(appointmentClockProvider);
    final scheduledIso = await showDialog<String?>(
      context: context,
      builder: (_) => ConfirmAppointmentDialog(
        appointment: appt,
        nowProvider: clock,
      ),
    );
    if (scheduledIso == null || !mounted) return;

    setState(() => _isActing = true);
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .confirmAppointment(appt.id, scheduledAt: scheduledIso);
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.doctorConfirmSuccess)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapDoctorAppointmentError(e, l10n))),
      );
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _rejectAppointment(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_isActing) return;
    final reason = await showDialog<String?>(
      context: context,
      builder: (_) => RejectOrCancelAppointmentDialog.reject(l10n),
    );
    if (reason == null || !mounted) return;

    setState(() => _isActing = true);
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .rejectAppointment(
            appt.id,
            reason: reason.trim().isEmpty ? null : reason.trim(),
          );
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.doctorRejectSuccess)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapDoctorAppointmentError(e, l10n))),
      );
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _completeAppointment(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_isActing) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.doctorCompleteConfirmTitle),
        content: Text(l10n.doctorCompleteConfirmMessage),
        actions: [
          TextButton(
            key: const Key('doctor_complete_dialog_cancel'),
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('doctor_complete_dialog_confirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.doctorCompleteButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isActing = true);
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .completeAppointment(appt.id);
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.doctorCompleteSuccess)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapDoctorAppointmentError(e, l10n))),
      );
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _cancelAppointment(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_isActing) return;
    final reason = await showDialog<String?>(
      context: context,
      builder: (_) => RejectOrCancelAppointmentDialog.cancel(l10n),
    );
    if (reason == null || !mounted) return;

    setState(() => _isActing = true);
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
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentCancelSuccess)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(mapDoctorAppointmentError(e, l10n))),
      );
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  void _openWritePrescription(AppointmentModel appt) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(
        '/doctor-home/appointments/${appt.id}/prescribe',
        extra: appt,
      );
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WritePrescriptionScreen(
            appointmentId: appt.id,
            initialAppointment: appt,
          ),
        ),
      );
    }
  }

  void _openPrescriptionDetail(String prescriptionId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctor-home/prescriptions/$prescriptionId');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              DoctorPrescriptionDetailScreen(prescriptionId: prescriptionId),
        ),
      );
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
            label: l10n.doctorTimelineWaitingDoctor,
            state: _TimelineStepState.current,
          ),
        );
        break;
      case 'confirmed':
        steps.add(
          _TimelineStep(
            label: l10n.doctorTimelineConfirmedByYou,
            subtitle: scheduledText ?? updatedText,
            state: _TimelineStepState.done,
          ),
        );
        break;
      case 'completed':
        steps.add(
          _TimelineStep(
            label: l10n.doctorTimelineConfirmedByYou,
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
            label: l10n.doctorTimelineRejectedByYou,
            subtitle: updatedText,
            state: _TimelineStepState.danger,
          ),
        );
        break;
      case 'cancelled':
        if (appt.scheduledAt != null) {
          steps.add(
            _TimelineStep(
              label: l10n.doctorTimelineConfirmedByYou,
              subtitle: scheduledText,
              state: _TimelineStepState.done,
            ),
          );
        }
        final cancelLabel = appt.cancelledBy == 'patient'
            ? l10n.doctorTimelineCancelledByPatient
            : (appt.cancelledBy == 'doctor'
                ? l10n.doctorTimelineCancelledByYou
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
    final session = ref.watch(sessionProvider);
    final verificationStatus = session.userProfile?.verificationStatus;
    final isApproved =
        verificationStatus?.trim().toLowerCase() == 'approved';
    final detailAsync =
        ref.watch(appointmentDetailProvider(widget.appointmentId));
    final prescriptionsAsync = ref.watch(prescriptionListProvider);
    final nowDhaka = ref.watch(appointmentClockProvider)();

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.appointmentDetailTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => LoadingView(
            key: const Key('doctor_appointment_detail_loading'),
            message: l10n.appointmentDetailLoading,
          ),
          error: (error, _) => ErrorStateView(
            key: const Key('doctor_appointment_detail_error'),
            message: _isNotFoundError(error)
                ? l10n.appointmentDetailNotFound
                : l10n.appointmentDetailLoadError,
            retryLabel: l10n.retry,
            retryButtonKey: const Key('doctor_appointment_detail_retry'),
            onRetry: () => ref.invalidate(
              appointmentDetailProvider(widget.appointmentId),
            ),
          ),
          data: (appt) {
            final patientName = (appt.patientName ?? '').trim().isNotEmpty
                ? appt.patientName!.trim()
                : l10n.doctorPatientNameUnknown;
            final demographics = formatPatientDemographics(
              age: appt.patientAge,
              gender: appt.patientGender,
              l10n: l10n,
              locale: locale,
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
            final canComplete = appt.canMarkCompleted(nowDhaka);
            final canWritePrescription =
                appt.status == 'confirmed' || appt.status == 'completed';

            final relatedPrescriptions = (prescriptionsAsync.value?.prescriptions ??
                    const [])
                .where((p) => p.appointmentId == appt.id)
                .toList();

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!isApproved) ...[
                        DoctorStatusBanner(
                          verificationStatus: verificationStatus,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                      ],
                      SectionHeader(
                        title: l10n.doctorPatientBasicsTitle,
                        icon: Icons.person_outline_rounded,
                      ),
                      AppCard(
                        key: const Key('doctor_detail_patient_card'),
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
                                        patientName,
                                        style: theme.textTheme.titleLarge
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (demographics.isNotEmpty) ...[
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          demographics,
                                          style: theme.textTheme.bodyLarge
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
                                  'doctor_detail_scheduled_time_box',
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

                      SectionHeader(
                        title: l10n.appointmentTimelineTitle,
                        icon: Icons.timeline_rounded,
                      ),
                      AppCard(
                        key: const Key('doctor_detail_timeline_card'),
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

                      AppCard(
                        key: const Key('doctor_detail_info_card'),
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
                            const Divider(height: AppSpacing.lg),
                            _InfoRow(
                              icon: appt.allowSummary
                                  ? Icons.description_outlined
                                  : Icons.visibility_off_outlined,
                              label: l10n.appointmentShareSummaryTitle,
                              value: appt.allowSummary
                                  ? (appt.status == 'confirmed'
                                      ? l10n.doctorSummarySharedLabel
                                      : l10n.pdfErrorAppointmentNotConfirmed)
                                  : l10n.doctorSummaryNotSharedByPatient,
                            ),
                            if (!appt.allowSummary)
                              const SizedBox.shrink(
                                key: Key('doctor_detail_summary_not_shared'),
                              ),
                            if (canDoctorViewPatientSummary(
                              appointment: appt,
                              isDoctorApproved: isApproved,
                            )) ...[
                              const SizedBox(height: AppSpacing.md),
                              SizedBox(
                                width: double.infinity,
                                height: 56,
                                child: FilledButton.tonalIcon(
                                  key: const Key(
                                    'doctor_detail_patient_summary_button',
                                  ),
                                  onPressed: (_isActing || _loadingSummary)
                                      ? null
                                      : () => _openPatientSummary(
                                            appt,
                                            l10n,
                                            isApproved,
                                          ),
                                  icon: _loadingSummary
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.picture_as_pdf_outlined,
                                        ),
                                  label: Text(
                                    _loadingSummary
                                        ? l10n.doctorPatientSummaryLoading
                                        : l10n.doctorPatientSummaryButton,
                                  ),
                                ),
                              ),
                            ],
                            if (_summaryError != null) ...[
                              const SizedBox(height: AppSpacing.sm),
                              Container(
                                key: const Key('doctor_detail_summary_error'),
                                width: double.infinity,
                                padding: const EdgeInsets.all(AppSpacing.md),
                                decoration: BoxDecoration(
                                  color: colorScheme.errorContainer,
                                  borderRadius: AppRadius.buttonBorder,
                                  border: Border.all(
                                    color: colorScheme.error,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      color: colorScheme.onErrorContainer,
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: Text(
                                        _summaryError!,
                                        style:
                                            theme.textTheme.bodyMedium?.copyWith(
                                          color: colorScheme.onErrorContainer,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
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

                      if (relatedPrescriptions.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        SectionHeader(
                          title: l10n.doctorAppointmentPrescriptionsTitle,
                          icon: Icons.medication_outlined,
                        ),
                        for (final rx in relatedPrescriptions)
                          AppCard(
                            key: Key('doctor_detail_rx_card_${rx.id}'),
                            margin:
                                const EdgeInsets.only(bottom: AppSpacing.md),
                            onTap: () => _openPrescriptionDetail(rx.id),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.prescriptionMedicinesCount(
                                          localizeDigits(
                                            '${rx.items.length}',
                                            locale,
                                          ),
                                        ),
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      Text(
                                        formatAppointmentDate(
                                          rx.appointmentDate,
                                          locale: locale,
                                        ),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PrescriptionStatusChip(status: rx.status),
                              ],
                            ),
                          ),
                      ],

                      if (isApproved) ...[
                        if (appt.status == 'requested') ...[
                          const SizedBox(height: AppSpacing.xl),
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 56,
                                  child: OutlinedButton.icon(
                                    key: const Key('doctor_detail_reject_button'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: colorScheme.error,
                                      side: BorderSide(
                                        color: colorScheme.error,
                                      ),
                                    ),
                                    onPressed: _isActing
                                        ? null
                                        : () => _rejectAppointment(appt, l10n),
                                    icon: const Icon(Icons.close_rounded),
                                    label: Text(l10n.doctorRejectButton),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: SizedBox(
                                  height: 56,
                                  child: FilledButton.icon(
                                    key:
                                        const Key('doctor_detail_confirm_button'),
                                    onPressed: _isActing
                                        ? null
                                        : () => _confirmAppointment(appt, l10n),
                                    icon: const Icon(Icons.check_rounded),
                                    label: Text(l10n.doctorConfirmButton),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (appt.status == 'confirmed') ...[
                          const SizedBox(height: AppSpacing.xl),
                          SizedBox(
                            height: 56,
                            child: FilledButton.icon(
                              key: const Key('doctor_detail_complete_button'),
                              onPressed: (_isActing || !canComplete)
                                  ? null
                                  : () => _completeAppointment(appt, l10n),
                              icon: const Icon(Icons.task_alt_rounded),
                              label: Text(l10n.doctorCompleteButton),
                            ),
                          ),
                          if (!canComplete) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              l10n.doctorCompleteTooEarlyHint,
                              key: const Key(
                                'doctor_detail_complete_early_hint',
                              ),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                        if (canWritePrescription) ...[
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            height: 56,
                            child: FilledButton.tonalIcon(
                              key: const Key(
                                'doctor_detail_write_prescription_button',
                              ),
                              onPressed: _isActing
                                  ? null
                                  : () => _openWritePrescription(appt),
                              icon: const Icon(Icons.edit_note_rounded),
                              label: Text(l10n.doctorWritePrescriptionButton),
                            ),
                          ),
                        ],
                        if (appt.status == 'confirmed') ...[
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            height: 56,
                            child: OutlinedButton.icon(
                              key: const Key('doctor_detail_cancel_button'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.error,
                                side: BorderSide(color: colorScheme.error),
                              ),
                              onPressed: _isActing
                                  ? null
                                  : () => _cancelAppointment(appt, l10n),
                              icon: const Icon(Icons.cancel_outlined),
                              label: Text(l10n.appointmentCancelButton),
                            ),
                          ),
                        ],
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
