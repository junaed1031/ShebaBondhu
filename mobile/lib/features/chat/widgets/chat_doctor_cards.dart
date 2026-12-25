import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class ChatDoctorCards extends ConsumerWidget {
  final List<ChatDoctorResultModel> doctors;
  final String locale;
  final void Function(ChatDoctorResultModel doctor) onViewProfile;
  final void Function(ChatDoctorResultModel doctor)? onRequestAppointment;

  const ChatDoctorCards({
    super.key,
    required this.doctors,
    required this.locale,
    required this.onViewProfile,
    this.onRequestAppointment,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (doctors.isEmpty) return const SizedBox.shrink();

    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
    final divisions =
        ref.watch(bdDivisionsProvider).value ?? kFallbackBdDivisions;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: doctors.map((doctor) {
          final specialtyDisplay = resolveSpecialtyDisplayName(
            specialtyId: doctor.specialtyId ?? doctor.specialty,
            specialtyName: doctor.specialty,
            locale: locale,
            catalog: specialties,
          );
          final locationDisplay = formatDoctorLocation(
            area: doctor.area,
            city: doctor.city,
            divisions: divisions,
            locale: locale,
          );
          final feeDisplay = formatConsultationFee(
            doctor.fee,
            locale: locale,
          );
          final reasonText = doctor.reason?.trim();

          return AppCard(
            key: Key('chat_doctor_card_${doctor.id}'),
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  doctor.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (specialtyDisplay != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: StatusChip(
                      label: specialtyDisplay,
                      icon: Icons.medical_services_outlined,
                      variant: StatusChipVariant.info,
                    ),
                  ),
                ],
                if (reasonText != null && reasonText.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          reasonText,
                          key: Key('chat_doctor_reason_${doctor.id}'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (locationDisplay != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Icon(
                        Icons.place_outlined,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          locationDisplay,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (feeDisplay != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Icon(
                        Icons.payments_outlined,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          feeDisplay,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (onRequestAppointment != null) ...[
                  SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      key: Key('chat_doctor_request_appointment_${doctor.id}'),
                      onPressed: () => onRequestAppointment!(doctor),
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(l10n.requestAppointment),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: Key('chat_doctor_view_profile_${doctor.id}'),
                    onPressed: () => onViewProfile(doctor),
                    icon: const Icon(Icons.person_search_outlined, size: 20),
                    label: Text(l10n.doctorViewProfile),
                  ),
                ),
              ],
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}
