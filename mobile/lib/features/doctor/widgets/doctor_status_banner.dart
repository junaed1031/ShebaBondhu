import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';

class DoctorStatusBanner extends StatelessWidget {
  final String? verificationStatus;

  const DoctorStatusBanner({
    super.key,
    required this.verificationStatus,
  });

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);

    final normalized = (verificationStatus ?? 'pending').trim().toLowerCase();

    final Color bg;
    final Color fg;
    final Color accent;
    final IconData icon;
    final String message;
    final Key bannerKey;

    switch (normalized) {
      case 'approved':
        bg = appColors.successContainer;
        fg = appColors.onSuccessContainer;
        accent = appColors.success;
        icon = Icons.verified_rounded;
        message = l10n.doctorStatusBannerApproved;
        bannerKey = const Key('doctor_status_banner_approved');
        break;
      case 'rejected':
        bg = appColors.dangerContainer;
        fg = appColors.onDangerContainer;
        accent = appColors.danger;
        icon = Icons.cancel_outlined;
        message = l10n.doctorStatusBannerRejected;
        bannerKey = const Key('doctor_status_banner_rejected');
        break;
      case 'pending':
      default:
        bg = appColors.warningContainer;
        fg = appColors.onWarningContainer;
        accent = appColors.warning;
        icon = Icons.hourglass_top_rounded;
        message = l10n.doctorStatusBannerPending;
        bannerKey = const Key('doctor_status_banner_pending');
        break;
    }

    return Container(
      key: bannerKey,
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent, size: 24),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
