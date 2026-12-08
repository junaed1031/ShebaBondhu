import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/prescription_status_chip.dart';
import 'package:sheba_bondhu/features/doctor_home/screens/doctor_prescription_detail_screen.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class DoctorPrescriptionListScreen extends ConsumerWidget {
  const DoctorPrescriptionListScreen({super.key});

  void _openDetail(BuildContext context, PrescriptionModel rx) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctor-home/prescriptions/${rx.id}');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DoctorPrescriptionDetailScreen(prescriptionId: rx.id),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final listAsync = ref.watch(prescriptionListProvider);

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.doctorSentPrescriptionsTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          key: const Key('doctor_prescription_list_refresh'),
          onRefresh: () => ref.read(prescriptionListProvider.notifier).refresh(),
          child: listAsync.when(
            loading: () => LoadingView(
              key: const Key('doctor_prescription_list_loading'),
              message: l10n.prescriptionsLoading,
            ),
            error: (_, _) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                AppCard(
                  child: ErrorStateView(
                    key: const Key('doctor_prescription_list_error'),
                    message: l10n.prescriptionsLoadError,
                    retryLabel: l10n.retry,
                    retryButtonKey:
                        const Key('doctor_prescription_list_retry'),
                    onRetry: () =>
                        ref.read(prescriptionListProvider.notifier).refresh(),
                  ),
                ),
              ],
            ),
            data: (state) {
              if (state.prescriptions.isEmpty) {
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    AppCard(
                      child: EmptyStateView(
                        key: const Key('doctor_prescription_list_empty'),
                        icon: Icons.medication_outlined,
                        title: l10n.doctorSentPrescriptionsEmptyTitle,
                        message: l10n.doctorSentPrescriptionsEmptyMessage,
                      ),
                    ),
                  ],
                );
              }

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  for (final rx in state.prescriptions)
                    AppCard(
                      key: Key('doctor_prescription_card_${rx.id}'),
                      margin: const EdgeInsets.only(bottom: AppSpacing.md),
                      onTap: () => _openDetail(context, rx),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  rx.patientName.isNotEmpty
                                      ? rx.patientName
                                      : l10n.doctorPatientNameUnknown,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              PrescriptionStatusChip(status: rx.status),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${formatAppointmentDate(rx.appointmentDate, locale: locale)} • ${l10n.prescriptionMedicinesCount(localizeDigits('${rx.items.length}', locale))}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (state.hasMore) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton(
                        key: const Key('doctor_prescription_load_more_button'),
                        onPressed: state.isLoadingMore
                            ? null
                            : () => ref
                                .read(prescriptionListProvider.notifier)
                                .loadMore(),
                        child: state.isLoadingMore
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(l10n.prescriptionsLoadMore),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
