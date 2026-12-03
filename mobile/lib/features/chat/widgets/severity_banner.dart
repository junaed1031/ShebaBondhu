import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/shared/widgets/coming_soon_screen.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';

enum SeverityCardKind {
  none,
  yellow,
  red,
  selfHarm,
}

enum GuardianAlertStatusKind {
  notified,
  alertFailed,
  noGuardian,
}

class SeverityCardResolution {
  final SeverityCardKind kind;
  final GuardianAlertStatusKind? guardianStatus;
  final bool showCall999;
  final bool showNearestHospitals;
  final bool showGuardianStatus;
  final bool showFindDoctor;

  const SeverityCardResolution({
    required this.kind,
    this.guardianStatus,
    this.showCall999 = false,
    this.showNearestHospitals = false,
    this.showGuardianStatus = false,
    this.showFindDoctor = false,
  });

  const SeverityCardResolution.none()
      : kind = SeverityCardKind.none,
        guardianStatus = null,
        showCall999 = false,
        showNearestHospitals = false,
        showGuardianStatus = false,
        showFindDoctor = false;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SeverityCardResolution &&
        other.kind == kind &&
        other.guardianStatus == guardianStatus &&
        other.showCall999 == showCall999 &&
        other.showNearestHospitals == showNearestHospitals &&
        other.showGuardianStatus == showGuardianStatus &&
        other.showFindDoctor == showFindDoctor;
  }

  @override
  int get hashCode => Object.hash(
        kind,
        guardianStatus,
        showCall999,
        showNearestHospitals,
        showGuardianStatus,
        showFindDoctor,
      );
}

bool _isSelfHarmTriage({
  String? reasonCode,
  Map<String, dynamic>? metadata,
}) {
  if (reasonCode != null && reasonCode.trim().toLowerCase() == 'self_harm') {
    return true;
  }
  if (metadata != null) {
    final metaReason = metadata['reason_code']?.toString().trim().toLowerCase();
    if (metaReason == 'self_harm') {
      return true;
    }
    final ruleIds = metadata['rule_ids'];
    if (ruleIds is List) {
      for (final id in ruleIds) {
        if (id.toString().trim().toLowerCase() == 'self_harm') {
          return true;
        }
      }
    }
  }
  return false;
}

SeverityCardResolution mapSeverityToCard({
  required String? severity,
  String? reasonCode,
  Map<String, dynamic>? metadata,
  bool guardianNotified = false,
  bool hasGuardians = false,
}) {
  final normalized = severity?.trim().toLowerCase();
  switch (normalized) {
    case 'red':
      if (_isSelfHarmTriage(reasonCode: reasonCode, metadata: metadata)) {
        return const SeverityCardResolution(
          kind: SeverityCardKind.selfHarm,
          guardianStatus: null,
          showCall999: true,
          showNearestHospitals: false,
          showGuardianStatus: false,
          showFindDoctor: false,
        );
      }
      final GuardianAlertStatusKind guardianStatus;
      if (guardianNotified) {
        guardianStatus = GuardianAlertStatusKind.notified;
      } else if (hasGuardians) {
        guardianStatus = GuardianAlertStatusKind.alertFailed;
      } else {
        guardianStatus = GuardianAlertStatusKind.noGuardian;
      }
      return SeverityCardResolution(
        kind: SeverityCardKind.red,
        guardianStatus: guardianStatus,
        showCall999: true,
        showNearestHospitals: true,
        showGuardianStatus: true,
        showFindDoctor: false,
      );
    case 'yellow':
      return const SeverityCardResolution(
        kind: SeverityCardKind.yellow,
        showFindDoctor: true,
      );
    case 'green':
    default:
      return const SeverityCardResolution.none();
  }
}

enum SeverityBannerLevel {
  info,
  warning,
  danger,
}

class SeverityBanner extends StatelessWidget {
  final SeverityBannerLevel level;
  final String title;
  final String message;
  final IconData? icon;
  final Widget? action;

  const SeverityBanner({
    super.key,
    required this.level,
    required this.title,
    required this.message,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final appColors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    final Color containerColor;
    final Color onContainerColor;
    final Color accentColor;
    final IconData defaultIcon;

    switch (level) {
      case SeverityBannerLevel.info:
        containerColor = appColors.infoContainer;
        onContainerColor = appColors.onInfoContainer;
        accentColor = appColors.info;
        defaultIcon = Icons.info_outline_rounded;
        break;
      case SeverityBannerLevel.warning:
        containerColor = appColors.warningContainer;
        onContainerColor = appColors.onWarningContainer;
        accentColor = appColors.warning;
        defaultIcon = Icons.warning_amber_rounded;
        break;
      case SeverityBannerLevel.danger:
        containerColor = appColors.dangerContainer;
        onContainerColor = appColors.onDangerContainer;
        accentColor = appColors.danger;
        defaultIcon = Icons.emergency_rounded;
        break;
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: accentColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon ?? defaultIcon,
                color: accentColor,
                size: 24,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: onContainerColor,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      message,
                      style: textTheme.bodyLarge?.copyWith(
                        color: onContainerColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: AppSpacing.md),
            action!,
          ],
        ],
      ),
    );
  }
}

class YellowDoctorCard extends StatelessWidget {
  final VoidCallback? onFindDoctor;

  const YellowDoctorCard({
    super.key,
    this.onFindDoctor,
  });

  void _openDoctorScreen(BuildContext context) {
    if (onFindDoctor != null) {
      onFindDoctor!();
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/doctor');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ComingSoonScreen(
            feature: ComingSoonFeature.doctor,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final appColors = context.appColors;

    return SeverityBanner(
      level: SeverityBannerLevel.warning,
      icon: Icons.medical_information_outlined,
      title: l10n?.triageYellowTitle ?? 'Doctor recommended',
      message: l10n?.triageYellowMessage ?? 'Please see a doctor soon',
      action: PrimaryButton(
        buttonKey: const Key('find_doctor_button'),
        label: l10n?.findADoctor ?? 'Find a doctor',
        icon: Icons.medical_services_outlined,
        backgroundColor: appColors.warning,
        foregroundColor: appColors.onWarning,
        onPressed: () => _openDoctorScreen(context),
      ),
    );
  }
}
