import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/doctor/widgets/appointment_status_chip.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

enum AppointmentSegment {
  upcoming,
  requests,
  past,
}

class AppointmentListScreen extends StatelessWidget {
  final AppointmentSegment initialSegment;

  const AppointmentListScreen({
    super.key,
    this.initialSegment = AppointmentSegment.upcoming,
  });

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.myAppointmentsTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: AppointmentListView(initialSegment: initialSegment),
      ),
    );
  }
}

class AppointmentListView extends ConsumerStatefulWidget {
  final AppointmentSegment initialSegment;

  const AppointmentListView({
    super.key,
    this.initialSegment = AppointmentSegment.upcoming,
  });

  @override
  ConsumerState<AppointmentListView> createState() =>
      _AppointmentListViewState();
}

class _AppointmentListViewState extends ConsumerState<AppointmentListView> {
  late AppointmentSegment _segment;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialSegment;
  }

  List<AppointmentModel> _filterBySegment(List<AppointmentModel> all) {
    switch (_segment) {
      case AppointmentSegment.upcoming:
        return all.where((a) => a.isUpcoming).toList();
      case AppointmentSegment.requests:
        return all.where((a) => a.isRequest).toList();
      case AppointmentSegment.past:
        return all.where((a) => a.isPast).toList();
    }
  }

  void _openDetail(AppointmentModel appt) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/appointments/${appt.id}');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AppointmentDetailScreen(appointmentId: appt.id),
        ),
      );
    }
  }

  (String title, String message, IconData icon) _emptyCopy(
    AppLocalizations l10n,
  ) {
    switch (_segment) {
      case AppointmentSegment.upcoming:
        return (
          l10n.appointmentsEmptyUpcomingTitle,
          l10n.appointmentsEmptyUpcomingMessage,
          Icons.event_available_outlined,
        );
      case AppointmentSegment.requests:
        return (
          l10n.appointmentsEmptyRequestsTitle,
          l10n.appointmentsEmptyRequestsMessage,
          Icons.schedule_send_outlined,
        );
      case AppointmentSegment.past:
        return (
          l10n.appointmentsEmptyPastTitle,
          l10n.appointmentsEmptyPastMessage,
          Icons.history_outlined,
        );
    }
  }

  String _extractErrorCode(Object error) {
    if (error is ApiException) {
      return error.code;
    }
    if (error is DioException) {
      return ApiException.fromDioException(error).code;
    }
    return error.runtimeType.toString();
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
    final listAsync = ref.watch(appointmentListProvider);

    return RefreshIndicator(
      key: const Key('appointments_refresh_indicator'),
      onRefresh: () => ref.read(appointmentListProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          SegmentedButton<AppointmentSegment>(
            key: const Key('appointments_segment_control'),
            segments: [
              ButtonSegment<AppointmentSegment>(
                value: AppointmentSegment.upcoming,
                label: Text(l10n.appointmentsSegmentUpcoming),
              ),
              ButtonSegment<AppointmentSegment>(
                value: AppointmentSegment.requests,
                label: Text(l10n.appointmentsSegmentRequests),
              ),
              ButtonSegment<AppointmentSegment>(
                value: AppointmentSegment.past,
                label: Text(l10n.appointmentsSegmentPast),
              ),
            ],
            selected: {_segment},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                setState(() {
                  _segment = selection.first;
                });
              }
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          listAsync.when(
            loading: () => AppCard(
              child: LoadingView(
                key: const Key('appointments_loading'),
                message: l10n.appointmentsLoading,
              ),
            ),
            error: (error, _) {
              final errorMessage = kDebugMode
                  ? '${l10n.appointmentsLoadError} (${_extractErrorCode(error)})'
                  : l10n.appointmentsLoadError;
              return AppCard(
                child: ErrorStateView(
                  key: const Key('appointments_error'),
                  message: errorMessage,
                  retryLabel: l10n.retry,
                  retryButtonKey: const Key('appointments_retry_button'),
                  onRetry: () =>
                      ref.read(appointmentListProvider.notifier).refresh(),
                ),
              );
            },
            data: (data) {
              final items = _filterBySegment(data.appointments);
              if (items.isEmpty) {
                final (emptyTitle, emptyMsg, emptyIcon) = _emptyCopy(l10n);
                return AppCard(
                  child: EmptyStateView(
                    key: Key('appointments_empty_${_segment.name}'),
                    icon: emptyIcon,
                    title: emptyTitle,
                    message: emptyMsg,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...items.map((appt) {
                    final specialtyLabel = resolveSpecialtyDisplayName(
                      specialtyId: appt.specialty,
                      specialtyName: appt.specialtyName,
                      locale: locale,
                      catalog: specialties,
                    );
                    final scheduledFormatted =
                        appt.isUpcoming && appt.scheduledAt != null
                            ? formatScheduledDateTime(
                                appt.scheduledAt,
                                locale: locale,
                              )
                            : null;
                    final dateText = formatAppointmentDate(
                      appt.preferredDate,
                      locale: locale,
                    );
                    final timeText =
                        (appt.isUpcoming && appt.scheduledAt != null)
                            ? (formatScheduledClockTime(
                                  appt.scheduledAt,
                                  locale: locale,
                                ) ??
                                formatPreferredTimeLabel(
                                  appt.preferredTime,
                                  l10n: l10n,
                                  locale: locale,
                                ))
                            : formatPreferredTimeLabel(
                                appt.preferredTime,
                                l10n: l10n,
                                locale: locale,
                              );

                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: AppCard(
                        key: Key('appointment_card_${appt.id}'),
                        onTap: () => _openDetail(appt),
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
                                        style: theme.textTheme.titleMedium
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
                            const SizedBox(height: AppSpacing.md),
                            Wrap(
                              spacing: AppSpacing.lg,
                              runSpacing: AppSpacing.xs,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.calendar_today_outlined,
                                      size: 16,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      scheduledFormatted ?? dateText,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                if (scheduledFormatted == null)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.access_time_rounded,
                                        size: 16,
                                        color: colorScheme.primary,
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      Text(
                                        timeText,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  if (data.isLoadingMore)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (data.loadMoreError != null)
                    AppCard(
                      child: ErrorStateView(
                        message: kDebugMode
                            ? '${l10n.appointmentsLoadMoreError} (${_extractErrorCode(data.loadMoreError!)})'
                            : l10n.appointmentsLoadMoreError,
                        retryLabel: l10n.retry,
                        onRetry: () => ref
                            .read(appointmentListProvider.notifier)
                            .loadMore(),
                      ),
                    )
                  else if (data.hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          key: const Key('appointments_load_more_button'),
                          onPressed: () => unawaited(
                            ref
                                .read(appointmentListProvider.notifier)
                                .loadMore(),
                          ),
                          icon: const Icon(Icons.expand_more_rounded),
                          label: Text(l10n.appointmentsLoadMore),
                        ),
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
}
