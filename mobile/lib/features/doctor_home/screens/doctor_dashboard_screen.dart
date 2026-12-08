import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_status_banner.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class DoctorDashboardBody extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (completeProfilePrompt != null) ...[
          completeProfilePrompt!,
          const SizedBox(height: AppSpacing.lg),
        ],
        Text(
          welcomeText,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (profile != null) ...[
          DoctorStatusBanner(verificationStatus: profile!.verificationStatus),
          const SizedBox(height: AppSpacing.lg),
        ],
        AppCard(
          child: EmptyStateView(
            key: const Key('doctor_home_appointments_placeholder'),
            icon: Icons.calendar_month_outlined,
            title: l10n.doctorHomeAppointmentsComingSoon,
            message: l10n.doctorHomeAppointmentsComingSoonDesc,
          ),
        ),
      ],
    );
  }
}
