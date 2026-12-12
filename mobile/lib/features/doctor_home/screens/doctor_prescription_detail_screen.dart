import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/prescription_status_chip.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class DoctorPrescriptionDetailScreen extends ConsumerWidget {
  final String prescriptionId;

  const DoctorPrescriptionDetailScreen({
    super.key,
    required this.prescriptionId,
  });

  bool _isNotFoundError(Object error) {
    if (error is ApiException) {
      return error.statusCode == 404 || error.code == 'NOT_FOUND';
    }
    return false;
  }

  String _formatItemSchedule(
    PrescriptionItemModel item,
    String locale,
  ) {
    final freq = item.rawFrequencyText;
    final times = item.effectiveTimes;
    if (times.isNotEmpty) {
      final formattedTimes = times
          .map((t) => formatStorageTime(t, locale: locale))
          .join(', ');
      if (freq != null && freq.isNotEmpty) {
        return '$freq ($formattedTimes)';
      }
      return formattedTimes;
    }
    return freq ?? '';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final detailAsync = ref.watch(prescriptionDetailProvider(prescriptionId));

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.doctorPrescriptionDetailTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => LoadingView(
            key: const Key('doctor_prescription_detail_loading'),
            message: l10n.prescriptionReviewLoading,
          ),
          error: (error, _) => ErrorStateView(
            key: const Key('doctor_prescription_detail_error'),
            message: _isNotFoundError(error)
                ? l10n.prescriptionReviewNotFound
                : l10n.prescriptionReviewLoadError,
            retryLabel: l10n.retry,
            retryButtonKey: const Key('doctor_prescription_detail_retry'),
            onRetry: () =>
                ref.invalidate(prescriptionDetailProvider(prescriptionId)),
          ),
          data: (rx) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppCard(
                        key: const Key('doctor_prescription_detail_header'),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rx.patientName.isNotEmpty
                                        ? rx.patientName
                                        : l10n.doctorPatientNameUnknown,
                                    style:
                                        theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${l10n.prescriptionAppointmentDateLabel}: ${formatAppointmentDate(rx.appointmentDate, locale: locale)}',
                                    style:
                                        theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            PrescriptionStatusChip(status: rx.status),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      SectionHeader(
                        title: l10n.prescriptionMedicinesSectionTitle,
                        icon: Icons.medication_outlined,
                      ),
                      for (final item in rx.items) ...[
                        AppCard(
                          key: Key('doctor_prescription_item_${item.id}'),
                          margin: const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.doseText != null &&
                                              item.doseText!.isNotEmpty
                                          ? '${item.medicineName} (${item.doseText})'
                                          : item.medicineName,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  if (item.durationDays != null)
                                    Text(
                                      l10n.prescriptionDurationDays(
                                        localizeDigits(
                                          '${item.durationDays}',
                                          locale,
                                        ),
                                      ),
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              if (_formatItemSchedule(item, locale)
                                  .isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  _formatItemSchedule(item, locale),
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (item.instructions != null &&
                                  item.instructions!.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  item.instructions!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      if (rx.doctorNote != null &&
                          rx.doctorNote!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        AppCard(
                          key: const Key('doctor_prescription_detail_note'),
                          title: l10n.prescriptionDoctorNoteTitle,
                          icon: Icons.notes_rounded,
                          child: Text(
                            rx.doctorNote!,
                            style: theme.textTheme.bodyLarge,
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
