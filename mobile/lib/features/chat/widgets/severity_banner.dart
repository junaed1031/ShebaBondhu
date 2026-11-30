import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/shared/widgets/coming_soon_screen.dart';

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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF3E2E00) : Colors.amber.shade50;
    final borderColor =
        isDark ? Colors.amber.shade400 : Colors.amber.shade700;
    final fgColor = isDark ? Colors.amber.shade100 : Colors.amber.shade900;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                Icons.medical_information_outlined,
                color: fgColor,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n?.triageYellowMessage ?? 'Please see a doctor soon',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: fgColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: FilledButton.tonalIcon(
              key: const Key('find_doctor_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                backgroundColor: isDark
                    ? Colors.amber.shade800
                    : Colors.amber.shade200,
                foregroundColor: fgColor,
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () => _openDoctorScreen(context),
              icon: const Icon(Icons.medical_services_outlined, size: 22),
              label: Text(l10n?.findADoctor ?? 'Find a doctor'),
            ),
          ),
        ],
      ),
    );
  }
}
