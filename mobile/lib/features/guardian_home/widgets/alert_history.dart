import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:url_launcher/url_launcher.dart';

/// Displays paginated alert history for a connected patient, including
/// missed-dose details and emergency reading/location details.
class AlertHistorySection extends ConsumerWidget {
  final String patientId;
  final EmergencyUrlLauncher? urlLauncher;

  const AlertHistorySection({
    super.key,
    required this.patientId,
    this.urlLauncher,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final alertsAsync = ref.watch(guardianPatientAlertsProvider(patientId));

    return Container(
      key: const Key('guardian_alert_history_section'),
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.notifications_active_outlined,
                  color: theme.colorScheme.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n?.alertHistoryTitle ?? 'Alert History',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          alertsAsync.when(
            loading: () => Container(
              key: const Key('guardian_alerts_loading'),
              padding: const EdgeInsets.symmetric(vertical: 28),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const CircularProgressIndicator(strokeWidth: 2.5),
                  const SizedBox(height: 12),
                  Text(
                    l10n?.loadingAlerts ?? 'Loading alerts...',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            error: (err, _) {
              if (isForbiddenError(err)) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              return Container(
                key: const Key('guardian_alerts_error'),
                padding: const EdgeInsets.symmetric(vertical: 20),
                alignment: Alignment.center,
                child: Column(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: theme.colorScheme.error,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n?.failedToLoadAlerts ??
                          'Could not load alert history',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      key: const Key('guardian_alerts_retry_button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 48),
                      ),
                      onPressed: () => ref
                          .read(
                              guardianPatientAlertsProvider(patientId).notifier)
                          .refresh(),
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(l10n?.retry ?? 'Retry'),
                    ),
                  ],
                ),
              );
            },
            data: (state) {
              if (state.alerts.isEmpty) {
                return Container(
                  key: const Key('guardian_alerts_empty'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  alignment: Alignment.center,
                  child: Text(
                    l10n?.noAlertsYet ?? 'No alerts recorded yet',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 16,
                    ),
                    textAlign: TextAlign.center,
                  ),
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final alert in state.alerts)
                    _AlertItemCard(
                      alert: alert,
                      locale: locale,
                      l10n: l10n,
                      urlLauncher: urlLauncher,
                    ),
                  if (state.loadMoreError != null &&
                      !isForbiddenError(state.loadMoreError)) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n?.failedToLoadAlerts ??
                          'Could not load alert history',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (state.hasMore) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('alerts_load_more_button'),
                        onPressed: state.isLoadingMore
                            ? null
                            : () => ref
                                .read(guardianPatientAlertsProvider(patientId)
                                    .notifier)
                                .loadMore(),
                        icon: state.isLoadingMore
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.expand_more_rounded),
                        label: Text(
                          l10n?.loadMoreAlerts ?? 'Load more',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AlertItemCard extends StatelessWidget {
  final GuardianAlertItemModel alert;
  final String locale;
  final AppLocalizations? l10n;
  final EmergencyUrlLauncher? urlLauncher;

  const _AlertItemCard({
    required this.alert,
    required this.locale,
    required this.l10n,
    this.urlLauncher,
  });

  Future<void> _openLocationInMaps(
    BuildContext context,
    GuardianAlertLocationModel location,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final uri = EmergencyCard.buildLocationPinMapsUri(
      location.lat,
      location.lng,
    );
    final launcher = urlLauncher ??
        ((Uri target) => launchUrl(
              target,
              mode: LaunchMode.externalApplication,
            ));

    bool opened = false;
    try {
      opened = await launcher(uri);
    } catch (_) {
      opened = false;
    }

    if (!opened && context.mounted) {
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timeStr = formatReadingDateTime(alert.createdAt, locale: locale);
    final isMissed = alert.type == 'missed_dose';
    final isLate = alert.type == 'dose_taken_late';
    final isEmergency = alert.type == 'emergency';
    final isYellowTriage = alert.type == 'triage_yellow';

    final IconData icon;
    final Color iconColor;
    if (isEmergency) {
      icon = Icons.emergency_rounded;
      iconColor = Colors.red.shade700;
    } else if (isYellowTriage) {
      icon = Icons.medical_information_outlined;
      iconColor = theme.colorScheme.primary;
    } else if (isMissed) {
      icon = Icons.medication_liquid_rounded;
      iconColor = Colors.red.shade700;
    } else if (isLate) {
      icon = Icons.check_circle_outline_rounded;
      iconColor = Colors.amber.shade800;
    } else {
      icon = Icons.notifications_outlined;
      iconColor = theme.colorScheme.primary;
    }

    final missedDoses = alert.missedDoses;
    final latestReading = isEmergency ? alert.latestReading : null;
    final location = isEmergency ? alert.location : null;
    final formattedReading = latestReading?.formatDisplay(
      locale: locale,
      mmHgLabel: l10n?.unitMmHg,
    );

    return Container(
      key: Key('guardian_alert_item_${alert.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                if (timeStr.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    timeStr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ],
                if (formattedReading != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n?.alertLatestReadingLabel(formattedReading) ??
                        'Latest reading: $formattedReading',
                    key: Key('guardian_alert_reading_${alert.id}'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
                if (location != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      key: Key('guardian_alert_open_maps_${alert.id}'),
                      onPressed: () => _openLocationInMaps(context, location),
                      icon: const Icon(Icons.map_outlined, size: 20),
                      label: Text(
                        l10n?.openLocationInMaps ?? 'Open location in Maps',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
                if (missedDoses != null && missedDoses.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n?.missedDoseDetailsLabel ?? 'Missed doses:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  for (final dose in missedDoses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 6,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${dose.medicineName} (${localizeDigits(formatTimeStringToDisplay(context, dose.scheduledTime), locale)})',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 14,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
