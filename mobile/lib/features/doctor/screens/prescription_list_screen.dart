import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/prescription_review_screen.dart';
import 'package:sheba_bondhu/features/doctor/widgets/prescription_status_chip.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class PrescriptionListScreen extends StatelessWidget {
  const PrescriptionListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    return Scaffold(
      appBar: AppTopBar(
        title: l10n.prescriptionsTitle,
        showProfileButton: false,
      ),
      body: const SafeArea(
        child: PrescriptionListView(),
      ),
    );
  }
}

class PrescriptionListView extends ConsumerWidget {
  const PrescriptionListView({super.key});

  void _openReview(BuildContext context, PrescriptionModel rx) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/prescriptions/${rx.id}');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PrescriptionReviewScreen(prescriptionId: rx.id),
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

    return RefreshIndicator(
      key: const Key('prescriptions_refresh_indicator'),
      onRefresh: () => ref.read(prescriptionListProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          listAsync.when(
            loading: () => AppCard(
              child: LoadingView(
                key: const Key('prescriptions_loading'),
                message: l10n.prescriptionsLoading,
              ),
            ),
            error: (_, _) => AppCard(
              child: ErrorStateView(
                key: const Key('prescriptions_error'),
                message: l10n.prescriptionsLoadError,
                retryLabel: l10n.retry,
                retryButtonKey: const Key('prescriptions_retry_button'),
                onRetry: () =>
                    ref.read(prescriptionListProvider.notifier).refresh(),
              ),
            ),
            data: (data) {
              if (data.prescriptions.isEmpty) {
                return AppCard(
                  child: EmptyStateView(
                    key: const Key('prescriptions_empty'),
                    icon: Icons.medication_liquid_outlined,
                    title: l10n.prescriptionsEmptyTitle,
                    message: l10n.prescriptionsEmptyMessage,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...data.prescriptions.map((rx) {
                    final dateLabel = formatAppointmentDate(
                      rx.appointmentDate,
                      locale: locale,
                    );
                    final countLabel = l10n.prescriptionMedicinesCount(
                      localizeDigits('${rx.items.length}', locale),
                    );
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: AppCard(
                        key: Key('prescription_card_${rx.id}'),
                        onTap: () => _openReview(context, rx),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    rx.doctorName,
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                PrescriptionStatusChip(status: rx.status),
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
                                      dateLabel,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.medication_outlined,
                                      size: 16,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      countLabel,
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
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
                        message: l10n.prescriptionsLoadMoreError,
                        retryLabel: l10n.retry,
                        onRetry: () => ref
                            .read(prescriptionListProvider.notifier)
                            .loadMore(),
                      ),
                    )
                  else if (data.hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.sm),
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          key: const Key('prescriptions_load_more_button'),
                          onPressed: () => unawaited(
                            ref
                                .read(prescriptionListProvider.notifier)
                                .loadMore(),
                          ),
                          icon: const Icon(Icons.expand_more_rounded),
                          label: Text(l10n.prescriptionsLoadMore),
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
