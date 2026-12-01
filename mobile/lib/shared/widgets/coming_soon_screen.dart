import 'package:flutter/material.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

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
    final theme = Theme.of(context);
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
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 52,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                title,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  l10n?.comingSoon ?? 'Coming Soon',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n?.comingSoonDesc ??
                    'This feature will be available in an upcoming update.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

