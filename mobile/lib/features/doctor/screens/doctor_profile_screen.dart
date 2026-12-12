import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/doctor_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_request_screen.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class DoctorProfileScreen extends ConsumerWidget {
  final String doctorId;
  final bool readOnly;
  final PublicDoctorModel? initialDoctor;

  const DoctorProfileScreen({
    super.key,
    required this.doctorId,
    this.readOnly = false,
    this.initialDoctor,
  });

  String _initialsFor(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'D';
    if (parts.length == 1) {
      return String.fromCharCode(parts.first.runes.first).toUpperCase();
    }
    final first = String.fromCharCode(parts.first.runes.first).toUpperCase();
    final last = String.fromCharCode(parts[1].runes.first).toUpperCase();
    return '$first$last';
  }

  bool _isNotFoundError(Object error) {
    if (error is ApiException) {
      return error.statusCode == 404 || error.code == 'NOT_FOUND';
    }
    return false;
  }

  Widget _buildDetailRow(
    BuildContext context, {
    required String label,
    required String? value,
    required IconData icon,
    required AppLocalizations l10n,
  }) {
    final theme = Theme.of(context);
    final isProvided = value != null && value.trim().isNotEmpty;
    final displayValue = isProvided ? value : l10n.noInfoProvided;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Icon(icon, size: 22, color: theme.colorScheme.primary),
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
                    displayValue,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight:
                          isProvided ? FontWeight.w600 : FontWeight.normal,
                      color: isProvided
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
    final divisions =
        ref.watch(bdDivisionsProvider).value ?? kFallbackBdDivisions;
    final profileAsync = ref.watch(doctorProfileProvider(doctorId));
    final role = ref.watch(sessionProvider.select((s) => s.userProfile?.role));
    final canRequestAppointment =
        !readOnly && role != 'guardian' && role != 'doctor';

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.doctorProfileTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: profileAsync.when(
          loading: () => LoadingView(
            key: const Key('doctor_profile_loading'),
            message: l10n.doctorProfileLoading,
          ),
          error: (error, _) => ErrorStateView(
            key: const Key('doctor_profile_error'),
            message: _isNotFoundError(error)
                ? l10n.doctorProfileNotFound
                : l10n.doctorProfileLoadError,
            retryLabel: l10n.retry,
            retryButtonKey: const Key('doctor_profile_retry_button'),
            onRetry: () => ref.invalidate(doctorProfileProvider(doctorId)),
          ),
          data: (doctor) {
            final specialtyDisplay = resolveSpecialtyDisplayName(
              specialtyId: doctor.specialty,
              specialtyName: doctor.specialtyName,
              specialtyEn: doctor.specialtyEn,
              specialtyBn: doctor.specialtyBn,
              locale: locale,
              catalog: specialties,
            );
            final localizedCity = displayCityName(
              doctor.city,
              divisions,
              locale,
            );
            final formattedFee = formatConsultationFee(
              doctor.consultationFee,
              locale: locale,
            );

            final detailRows = [
              _buildDetailRow(
                context,
                label: l10n.specialtyLabel,
                value: specialtyDisplay,
                icon: Icons.medical_services_outlined,
                l10n: l10n,
              ),
              _buildDetailRow(
                context,
                label: l10n.cityLabel,
                value: localizedCity,
                icon: Icons.location_city_outlined,
                l10n: l10n,
              ),
              _buildDetailRow(
                context,
                label: l10n.areaLabel,
                value: doctor.area,
                icon: Icons.place_outlined,
                l10n: l10n,
              ),
              _buildDetailRow(
                context,
                label: l10n.chamberAddressLabel,
                value: doctor.chamberAddress,
                icon: Icons.local_hospital_outlined,
                l10n: l10n,
              ),
              _buildDetailRow(
                context,
                label: l10n.consultationFeeLabel,
                value: formattedFee,
                icon: Icons.payments_outlined,
                l10n: l10n,
              ),
            ];

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppCard(
                        key: const Key('doctor_profile_header_card'),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 34,
                              backgroundColor: colorScheme.primaryContainer,
                              foregroundColor: colorScheme.onPrimaryContainer,
                              child: Text(
                                _initialsFor(doctor.name),
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.lg),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    doctor.name,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (specialtyDisplay != null) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    StatusChip(
                                      label: specialtyDisplay,
                                      icon: Icons.medical_services_outlined,
                                      variant: StatusChipVariant.info,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),

                      SectionHeader(
                        title: l10n.doctorChamberSectionTitle,
                        icon: Icons.local_hospital_outlined,
                      ),
                      AppCard(
                        key: const Key('doctor_profile_details_card'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < detailRows.length; i++) ...[
                              detailRows[i],
                              if (i < detailRows.length - 1)
                                const Divider(height: 1),
                            ],
                          ],
                        ),
                      ),

                      if (canRequestAppointment) ...[
                        const SizedBox(height: AppSpacing.xl),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: FilledButton.icon(
                            key: const Key('doctor_request_appointment_button'),
                            onPressed: () {
                              final router = GoRouter.maybeOf(context);
                              if (router != null) {
                                router.push(
                                  '/doctors/${doctor.id}/request',
                                  extra: doctor,
                                );
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => AppointmentRequestScreen(
                                      doctorId: doctor.id,
                                      initialDoctor: doctor,
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.calendar_today_outlined),
                            label: Text(l10n.requestAppointment),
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
