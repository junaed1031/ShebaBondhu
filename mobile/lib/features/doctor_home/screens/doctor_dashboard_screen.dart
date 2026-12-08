import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_status_banner.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_list_screen.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/appointment_request_card.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/confirm_appointment_dialog.dart';
import 'package:sheba_bondhu/features/doctor_home/widgets/reject_appointment_dialog.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

enum DoctorAppointmentTab {
  requests,
  upcoming,
  past,
}

class DoctorDashboardBody extends ConsumerStatefulWidget {
  final UserModel? profile;
  final String welcomeText;
  final Widget? completeProfilePrompt;

  const DoctorDashboardBody({
    super.key,
    required this.profile,
    required this.welcomeText,
    this.completeProfilePrompt,
  });

  @override
  ConsumerState<DoctorDashboardBody> createState() =>
      _DoctorDashboardBodyState();
}

class _DoctorDashboardBodyState extends ConsumerState<DoctorDashboardBody> {
  DoctorAppointmentTab _tab = DoctorAppointmentTab.requests;
  final Set<String> _busyAppointmentIds = <String>{};

  bool get _isApproved =>
      widget.profile?.verificationStatus?.trim().toLowerCase() == 'approved';

  List<AppointmentModel> _filterAppointments(List<AppointmentModel> all) {
    switch (_tab) {
      case DoctorAppointmentTab.requests:
        return all.where((a) => a.isRequest).toList();
      case DoctorAppointmentTab.upcoming:
        return all.where((a) => a.isUpcoming).toList();
      case DoctorAppointmentTab.past:
        return all.where((a) => a.isPast).toList();
    }
  }

  (String title, String message, IconData icon) _emptyCopy(
    AppLocalizations l10n,
  ) {
    switch (_tab) {
      case DoctorAppointmentTab.requests:
        return (
          l10n.doctorRequestsEmptyTitle,
          l10n.doctorRequestsEmptyMessage,
          Icons.inbox_outlined,
        );
      case DoctorAppointmentTab.upcoming:
        return (
          l10n.doctorUpcomingEmptyTitle,
          l10n.doctorUpcomingEmptyMessage,
          Icons.event_available_outlined,
        );
      case DoctorAppointmentTab.past:
        return (
          l10n.doctorPastEmptyTitle,
          l10n.doctorPastEmptyMessage,
          Icons.history_outlined,
        );
    }
  }

  void _openAppointmentDetail(AppointmentModel appt) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctor-home/appointments/${appt.id}');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DoctorAppointmentDetailScreen(appointmentId: appt.id),
        ),
      );
    }
  }

  void _openSentPrescriptions() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctor-home/prescriptions');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const DoctorPrescriptionListScreen(),
        ),
      );
    }
  }

  Future<void> _handleConfirm(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_busyAppointmentIds.contains(appt.id)) return;
    final clock = ref.read(appointmentClockProvider);
    final scheduledIso = await showDialog<String?>(
      context: context,
      builder: (_) => ConfirmAppointmentDialog(
        appointment: appt,
        nowProvider: clock,
      ),
    );
    if (scheduledIso == null || !mounted) return;

    setState(() {
      _busyAppointmentIds.add(appt.id);
    });
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .confirmAppointment(appt.id, scheduledAt: scheduledIso);
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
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
      ref.read(appointmentListProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() {
          _busyAppointmentIds.remove(appt.id);
        });
      }
    }
  }

  Future<void> _handleReject(
    AppointmentModel appt,
    AppLocalizations l10n,
  ) async {
    if (_busyAppointmentIds.contains(appt.id)) return;
    final reason = await showDialog<String?>(
      context: context,
      builder: (_) => RejectOrCancelAppointmentDialog.reject(l10n),
    );
    if (reason == null || !mounted) return;

    setState(() {
      _busyAppointmentIds.add(appt.id);
    });
    try {
      final updated = await ref
          .read(appointmentRepositoryProvider)
          .rejectAppointment(
            appt.id,
            reason: reason.trim().isEmpty ? null : reason.trim(),
          );
      if (!mounted) return;
      ref.read(appointmentListProvider.notifier).upsertAppointment(updated);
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
      ref.read(appointmentListProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() {
          _busyAppointmentIds.remove(appt.id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (!_isApproved) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (widget.completeProfilePrompt != null) ...[
            widget.completeProfilePrompt!,
            const SizedBox(height: AppSpacing.lg),
          ],
          Text(
            widget.welcomeText,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.profile != null)
            DoctorStatusBanner(
              verificationStatus: widget.profile!.verificationStatus,
            ),
        ],
      );
    }

    final appointmentsAsync = ref.watch(appointmentListProvider);

    return RefreshIndicator(
      key: const Key('doctor_home_refresh_indicator'),
      onRefresh: () => ref.read(appointmentListProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (widget.completeProfilePrompt != null) ...[
            widget.completeProfilePrompt!,
            const SizedBox(height: AppSpacing.lg),
          ],
          Text(
            widget.welcomeText,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (widget.profile != null) ...[
            DoctorStatusBanner(
              verificationStatus: widget.profile!.verificationStatus,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          AppCard(
            key: const Key('doctor_home_sent_prescriptions_button'),
            onTap: _openSentPrescriptions,
            child: Row(
              children: [
                Icon(Icons.medication_outlined, color: colorScheme.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    l10n.doctorSentPrescriptionsButton,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SegmentedButton<DoctorAppointmentTab>(
            key: const Key('doctor_appointments_tabs'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 52),
              textStyle: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            segments: [
              ButtonSegment<DoctorAppointmentTab>(
                value: DoctorAppointmentTab.requests,
                label: Text(
                  l10n.doctorTabRequests,
                  key: const Key('doctor_tab_requests'),
                ),
              ),
              ButtonSegment<DoctorAppointmentTab>(
                value: DoctorAppointmentTab.upcoming,
                label: Text(
                  l10n.doctorTabUpcoming,
                  key: const Key('doctor_tab_upcoming'),
                ),
              ),
              ButtonSegment<DoctorAppointmentTab>(
                value: DoctorAppointmentTab.past,
                label: Text(
                  l10n.doctorTabPast,
                  key: const Key('doctor_tab_past'),
                ),
              ),
            ],
            selected: <DoctorAppointmentTab>{_tab},
            onSelectionChanged: (selection) {
              if (selection.isEmpty) return;
              setState(() {
                _tab = selection.first;
              });
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          appointmentsAsync.when(
            loading: () => LoadingView(
              key: const Key('doctor_appointments_loading'),
              message: l10n.appointmentsLoading,
            ),
            error: (_, _) => AppCard(
              child: ErrorStateView(
                key: const Key('doctor_appointments_error'),
                message: l10n.appointmentsLoadError,
                retryLabel: l10n.retry,
                retryButtonKey: const Key('doctor_appointments_retry_button'),
                onRetry: () =>
                    ref.read(appointmentListProvider.notifier).refresh(),
              ),
            ),
            data: (listState) {
              final filtered = _filterAppointments(listState.appointments);
              if (filtered.isEmpty) {
                final (emptyTitle, emptyMessage, emptyIcon) = _emptyCopy(l10n);
                return AppCard(
                  child: EmptyStateView(
                    key: Key('doctor_appointments_empty_${_tab.name}'),
                    icon: emptyIcon,
                    title: emptyTitle,
                    message: emptyMessage,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final appt in filtered)
                    AppointmentRequestCard(
                      appointment: appt,
                      showActions: _isApproved,
                      isBusy: _busyAppointmentIds.contains(appt.id),
                      onTap: () => _openAppointmentDetail(appt),
                      onConfirm: () => _handleConfirm(appt, l10n),
                      onReject: () => _handleReject(appt, l10n),
                    ),
                  if (listState.hasMore) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        key: const Key('doctor_appointments_load_more_button'),
                        onPressed: listState.isLoadingMore
                            ? null
                            : () => ref
                                .read(appointmentListProvider.notifier)
                                .loadMore(),
                        child: listState.isLoadingMore
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(l10n.appointmentsLoadMore),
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
}
