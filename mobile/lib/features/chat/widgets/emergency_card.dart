import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/family/screens/family_screen.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:url_launcher/url_launcher.dart';

typedef EmergencyUrlLauncher = Future<bool> Function(Uri uri);

class EmergencyCard extends StatelessWidget {
  final SeverityCardResolution resolution;
  final LocationCoordinates? location;
  final Future<LocationCoordinates?> Function()? resolveLocation;
  final EmergencyUrlLauncher? urlLauncher;
  final VoidCallback? onConnectGuardian;

  const EmergencyCard({
    super.key,
    required this.resolution,
    this.location,
    this.resolveLocation,
    this.urlLauncher,
    this.onConnectGuardian,
  });

  static Uri buildCall999Uri() => Uri(scheme: 'tel', path: '999');

  static Uri buildNearestHospitalsMapsUri(LocationCoordinates? coords) {
    final query = (coords != null && coords.isValid)
        ? 'hospital near ${coords.lat},${coords.lng}'
        : 'hospital';
    return Uri.https(
      'www.google.com',
      '/maps/search/',
      {'api': '1', 'query': query},
    );
  }

  static Uri buildLocationPinMapsUri(double lat, double lng) {
    return Uri.https(
      'www.google.com',
      '/maps/search/',
      {'api': '1', 'query': '$lat,$lng'},
    );
  }

  Future<void> _launchCall999(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final dangerColor = context.appColors.danger;
    final uri = buildCall999Uri();
    final launcher = urlLauncher ?? ((Uri target) => launchUrl(target));

    bool launched = false;
    try {
      launched = await launcher(uri);
    } catch (_) {
      launched = false;
    }

    if (!launched && context.mounted) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.dialerLaunchFailed ??
                'Could not open the phone dialer. Please call 999.',
          ),
          backgroundColor: dangerColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _launchNearestHospitals(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final dangerColor = context.appColors.danger;

    LocationCoordinates? coords = location;
    if (coords == null && resolveLocation != null) {
      try {
        coords = await resolveLocation!();
      } catch (_) {
        coords = null;
      }
    }

    final uri = buildNearestHospitalsMapsUri(coords);
    final launcher = urlLauncher ??
        ((Uri target) => launchUrl(
              target,
              mode: LaunchMode.externalApplication,
            ));

    bool launched = false;
    try {
      launched = await launcher(uri);
    } catch (_) {
      launched = false;
    }

    if (!launched && context.mounted) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.mapsLaunchFailed ?? 'Could not open Maps on this device.',
          ),
          backgroundColor: dangerColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openFamilyTab(BuildContext context) {
    if (onConnectGuardian != null) {
      onConnectGuardian!();
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/family');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const FamilyScreen(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (resolution.kind != SeverityCardKind.red &&
        resolution.kind != SeverityCardKind.selfHarm) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final appColors = context.appColors;

    final cardDecoration = BoxDecoration(
      color: appColors.dangerContainer,
      borderRadius: AppRadius.cardBorder,
      border: Border.all(color: appColors.danger, width: 2),
    );
    const cardMargin = EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.sm,
      AppSpacing.md,
      AppSpacing.sm,
    );

    if (resolution.kind == SeverityCardKind.selfHarm) {
      return Container(
        key: const Key('emergency_self_harm_card'),
        width: double.infinity,
        margin: cardMargin,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.favorite_outline_rounded,
                  color: appColors.danger,
                  size: 28,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    l10n?.selfHarmSupportiveMessage ??
                        'You are not alone. Please reach out to someone you trust or call for help right now.',
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: appColors.onDangerContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              buttonKey: const Key('emergency_call_999_button'),
              label: l10n?.call999 ?? 'Call 999',
              icon: Icons.call_rounded,
              backgroundColor: appColors.danger,
              foregroundColor: appColors.onDanger,
              onPressed: () => _launchCall999(context),
            ),
          ],
        ),
      );
    }

    final String statusText;
    final IconData statusIcon;
    switch (resolution.guardianStatus) {
      case GuardianAlertStatusKind.notified:
        statusText =
            l10n?.guardianNotifiedStatus ?? 'Your guardian has been notified';
        statusIcon = Icons.check_circle_outline_rounded;
        break;
      case GuardianAlertStatusKind.alertFailed:
        statusText = l10n?.guardianAlertFailedStatus ??
            'Alert could not be sent, please call someone';
        statusIcon = Icons.warning_amber_rounded;
        break;
      case GuardianAlertStatusKind.noGuardian:
      case null:
        statusText =
            l10n?.noGuardianConnectedStatus ?? 'No guardian connected';
        statusIcon = Icons.person_add_alt_1_outlined;
        break;
    }

    return Container(
      key: const Key('emergency_red_card'),
      width: double.infinity,
      margin: cardMargin,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.emergency_rounded,
                color: appColors.danger,
                size: 28,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  l10n?.emergencySeriousTitle ?? 'This may be serious',
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: appColors.onDangerContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            buttonKey: const Key('emergency_call_999_button'),
            label: l10n?.call999 ?? 'Call 999',
            icon: Icons.call_rounded,
            backgroundColor: appColors.danger,
            foregroundColor: appColors.onDanger,
            onPressed: () => _launchCall999(context),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              key: const Key('emergency_nearest_hospitals_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: appColors.onDangerContainer,
                side: BorderSide(color: appColors.danger, width: 1.5),
                backgroundColor: theme.colorScheme.surface,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadius.buttonBorder,
                ),
              ),
              onPressed: () => _launchNearestHospitals(context),
              icon: const Icon(Icons.local_hospital_outlined),
              label: Text(l10n?.nearestHospitals ?? 'Nearest hospitals'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(statusIcon, color: appColors.onDangerContainer, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  statusText,
                  key: const Key('emergency_guardian_status'),
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: appColors.onDangerContainer,
                  ),
                ),
              ),
            ],
          ),
          if (resolution.guardianStatus ==
              GuardianAlertStatusKind.noGuardian) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('emergency_connect_guardian_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.surface,
                  foregroundColor: appColors.onDangerContainer,
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppRadius.buttonBorder,
                  ),
                ),
                onPressed: () => _openFamilyTab(context),
                icon: const Icon(Icons.group_add_outlined),
                label: Text(l10n?.connectAGuardian ?? 'Connect a guardian'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
