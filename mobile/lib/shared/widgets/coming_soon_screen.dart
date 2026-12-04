import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

enum ComingSoonFeature {
  shebaAi,
  doctor,
  family,
}

class ComingSoonScreen extends StatelessWidget {
  final ComingSoonFeature feature;

  const ComingSoonScreen({
    super.key,
    required this.feature,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolvedL10n =
        l10n ?? lookupAppLocalizations(const Locale('bn'));
    final canPop = ModalRoute.of(context)?.canPop ?? false;

    String title;
    IconData icon;

    switch (feature) {
      case ComingSoonFeature.shebaAi:
        title = resolvedL10n.navShebaAi;
        icon = Icons.chat_bubble_outline_rounded;
        break;
      case ComingSoonFeature.doctor:
        title = resolvedL10n.navDoctor;
        icon = Icons.medical_services_outlined;
        break;
      case ComingSoonFeature.family:
        title = resolvedL10n.navFamily;
        icon = Icons.people_outline_rounded;
        break;
    }

    return Scaffold(
      appBar: AppTopBar(
        title: title,
        showProfileButton: !canPop,
      ),
      body: EmptyStateView(
        icon: icon,
        title: resolvedL10n.comingSoon,
        message: resolvedL10n.comingSoonDesc,
      ),
    );
  }
}
