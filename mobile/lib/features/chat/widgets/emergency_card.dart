import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/family/screens/family_screen.dart';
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
    final errorColor = Theme.of(context).colorScheme.error;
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
            style: const TextStyle(fontSize: 15),
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _launchNearestHospitals(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final errorColor = Theme.of(context).colorScheme.error;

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
            style: const TextStyle(fontSize: 15),
          ),
          backgroundColor: errorColor,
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
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF450A0A) : Colors.red.shade50;
    final borderColor =
        isDark ? Colors.red.shade400 : const Color(0xFFB71C1C);
    final titleColor = isDark ? Colors.red.shade100 : const Color(0xFFB71C1C);
    final bodyColor = isDark ? Colors.red.shade50 : const Color(0xFF7F1D1D);
    final callBgColor =
        isDark ? Colors.red.shade700 : const Color(0xFFB71C1C);

    if (resolution.kind == SeverityCardKind.selfHarm) {
      return Container(
        key: const Key('emergency_self_harm_card'),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border(
            bottom: BorderSide(color: borderColor, width: 2),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n?.selfHarmSupportiveMessage ??
                  'You are not alone. Please reach out to someone you trust or call for help right now.',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w600,
                height: 1.4,
                color: bodyColor,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                key: const Key('emergency_call_999_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: callBgColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => _launchCall999(context),
                icon: const Icon(Icons.call_rounded, size: 24),
                label: Text(l10n?.call999 ?? 'Call 999'),
              ),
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          bottom: BorderSide(color: borderColor, width: 2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.emergency_rounded,
                color: titleColor,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n?.emergencySeriousTitle ?? 'This may be serious',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              key: const Key('emergency_call_999_button'),
              style: FilledButton.styleFrom(
                backgroundColor: callBgColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () => _launchCall999(context),
              icon: const Icon(Icons.call_rounded, size: 24),
              label: Text(l10n?.call999 ?? 'Call 999'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              key: const Key('emergency_nearest_hospitals_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: titleColor,
                side: BorderSide(color: borderColor, width: 1.5),
                backgroundColor: isDark
                    ? Colors.black.withValues(alpha: 0.25)
                    : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () => _launchNearestHospitals(context),
              icon: const Icon(Icons.local_hospital_outlined, size: 22),
              label: Text(l10n?.nearestHospitals ?? 'Nearest hospitals'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(statusIcon, color: bodyColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  key: const Key('emergency_guardian_status'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: bodyColor,
                  ),
                ),
              ),
            ],
          ),
          if (resolution.guardianStatus ==
              GuardianAlertStatusKind.noGuardian) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.tonalIcon(
                key: const Key('emergency_connect_guardian_button'),
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? Colors.red.shade900
                      : Colors.red.shade100,
                  foregroundColor: bodyColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => _openFamilyTab(context),
                icon: const Icon(Icons.group_add_outlined, size: 20),
                label: Text(l10n?.connectAGuardian ?? 'Connect a guardian'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
