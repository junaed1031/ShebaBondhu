import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class DoctorCard extends StatelessWidget {
  final PublicDoctorModel doctor;
  final String locale;
  final List<SpecialtyItem> specialties;
  final List<BdDivisionItem> divisions;
  final VoidCallback? onTap;

  const DoctorCard({
    super.key,
    required this.doctor,
    required this.locale,
    required this.specialties,
    required this.divisions,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final specialtyDisplay = resolveSpecialtyDisplayName(
      specialtyId: doctor.specialty,
      specialtyName: doctor.specialtyName,
      specialtyEn: doctor.specialtyEn,
      specialtyBn: doctor.specialtyBn,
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
      doctor.consultationFee,
      locale: locale,
    );

    return AppCard(
      key: Key('doctor_card_${doctor.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              child: const Icon(Icons.medical_services_outlined, size: 26),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    doctor.name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (specialtyDisplay != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    StatusChip(
                      label: specialtyDisplay,
                      icon: Icons.local_hospital_outlined,
                      variant: StatusChipVariant.info,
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
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.chevron_right_rounded,
              color: colorScheme.onSurfaceVariant,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }
}
