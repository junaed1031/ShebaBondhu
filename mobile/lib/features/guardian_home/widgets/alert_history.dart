import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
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

    return Column(
      key: const Key('guardian_alert_history_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n?.alertHistoryTitle ?? 'Alert History',
          icon: Icons.notifications_active_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        alertsAsync.when(
          loading: () => AppCard(
            child: LoadingView(
              key: const Key('guardian_alerts_loading'),
              message: l10n?.loadingAlerts ?? 'Loading alerts...',
            ),
          ),
          error: (err, _) {
            if (isForbiddenError(err)) {
              return const LoadingView(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
              );
            }
            return AppCard(
              child: ErrorStateView(
                key: const Key('guardian_alerts_error'),
                message:
                    l10n?.failedToLoadAlerts ?? 'Could not load alert history',
                retryLabel: l10n?.retry ?? 'Retry',
                retryButtonKey: const Key('guardian_alerts_retry_button'),
                onRetry: () => ref
                    .read(guardianPatientAlertsProvider(patientId).notifier)
                    .refresh(),
              ),
            );
          },
          data: (state) {
            if (state.alerts.isEmpty) {
              return AppCard(
                child: EmptyStateView(
                  key: const Key('guardian_alerts_empty'),
                  icon: Icons.notifications_none_rounded,
                  title: l10n?.noAlertsYet ?? 'No alerts recorded yet',
                  message: l10n?.noAlertsSubtitle ??
                      'Missed dose alerts and urgent health updates will appear here.',
                ),
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < state.alerts.length; i++)
                        _AlertTimelineItem(
                          alert: state.alerts[i],
                          isLast: i == state.alerts.length - 1,
                          locale: locale,
                          l10n: l10n,
                          urlLauncher: urlLauncher,
                        ),
                    ],
                  ),
                ),
                if (state.loadMoreError != null &&
                    !isForbiddenError(state.loadMoreError)) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    l10n?.failedToLoadAlerts ?? 'Could not load alert history',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (state.hasMore) ...[
                  const SizedBox(height: AppSpacing.sm),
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
                      label: Text(l10n?.loadMoreAlerts ?? 'Load more'),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AlertTimelineItem extends StatelessWidget {
  final GuardianAlertItemModel alert;
  final bool isLast;
  final String locale;
  final AppLocalizations? l10n;
  final EmergencyUrlLauncher? urlLauncher;

  const _AlertTimelineItem({
    required this.alert,
    required this.isLast,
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
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatRelativeAlertTime(
    String raw,
    AppLocalizations? l10n,
    String locale,
  ) {
    final parsed = DateTime.tryParse(raw)?.toLocal();
    if (parsed == null) {
      return formatReadingDateTime(raw, locale: locale);
    }
    final diff = DateTime.now().difference(parsed);
    if (diff.isNegative) {
      return formatReadingDateTime(raw, locale: locale);
    }
    if (diff.inMinutes < 1) {
      return l10n?.relativeTimeJustNow ?? 'Just now';
    }
    if (diff.inMinutes < 60) {
      final count = localizeDigits('${diff.inMinutes}', locale);
      return l10n?.relativeTimeMinutesAgo(count) ?? '${diff.inMinutes} min ago';
    }
    if (diff.inHours < 24) {
      final count = localizeDigits('${diff.inHours}', locale);
      return l10n?.relativeTimeHoursAgo(count) ?? '${diff.inHours} hr ago';
    }
    if (diff.inDays == 1) {
      return l10n?.relativeDateYesterday ?? 'Yesterday';
    }
    if (diff.inDays < 7) {
      final count = localizeDigits('${diff.inDays}', locale);
      return l10n?.relativeDateDaysAgo(count) ?? '${diff.inDays} days ago';
    }
    return formatReadingDateTime(raw, locale: locale);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;
    final timeStr = _formatRelativeAlertTime(alert.createdAt, l10n, locale);

    final isMissed = alert.type == 'missed_dose';
    final isConfirmed = alert.type == 'dose_confirmed';
    final isLate = alert.type == 'dose_taken_late';
    final isEmergency = alert.type == 'emergency';
    final isYellowTriage = alert.type == 'triage_yellow';

    final IconData icon;
    final Color iconColor;
    final Color badgeBgColor;

    if (isEmergency) {
      icon = Icons.emergency_rounded;
      iconColor = appColors.danger;
      badgeBgColor = appColors.dangerContainer;
    } else if (isMissed) {
      icon = Icons.medication_liquid_rounded;
      iconColor = appColors.danger;
      badgeBgColor = appColors.dangerContainer;
    } else if (isConfirmed) {
      icon = Icons.check_circle_rounded;
      iconColor = appColors.success;
      badgeBgColor = appColors.successContainer;
    } else if (isYellowTriage) {
      icon = Icons.medical_information_outlined;
      iconColor = appColors.warning;
      badgeBgColor = appColors.warningContainer;
    } else if (isLate) {
      icon = Icons.schedule_rounded;
      iconColor = appColors.warning;
      badgeBgColor = appColors.warningContainer;
    } else {
      icon = Icons.notifications_outlined;
      iconColor = appColors.info;
      badgeBgColor = appColors.infoContainer;
    }

    final missedDoses = alert.missedDoses;
    final latestReading = isEmergency ? alert.latestReading : null;
    final location = isEmergency ? alert.location : null;
    final formattedReading = latestReading?.formatDisplay(
      locale: locale,
      mmHgLabel: l10n?.unitMmHg,
    );

    return KeyedSubtree(
      key: Key('guardian_alert_item_${alert.id}'),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: badgeBgColor,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      color: colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: isLast ? 0 : AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.text,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (timeStr.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        timeStr,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (formattedReading != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        l10n?.alertLatestReadingLabel(formattedReading) ??
                            'Latest reading: $formattedReading',
                        key: Key('guardian_alert_reading_${alert.id}'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ],
                    if (location != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          key: Key('guardian_alert_open_maps_${alert.id}'),
                          onPressed: () =>
                              _openLocationInMaps(context, location),
                          icon: const Icon(Icons.map_outlined, size: 20),
                          label: Text(
                            l10n?.openLocationInMaps ??
                                'Open location in Maps',
                          ),
                        ),
                      ),
                    ],
                    if (missedDoses != null && missedDoses.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        l10n?.missedDoseDetailsLabel ?? 'Missed doses:',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      for (final dose in missedDoses)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                          child: Row(
                            children: [
                              Icon(
                                Icons.circle,
                                size: 6,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  '${dose.medicineName} (${localizeDigits(formatTimeStringToDisplay(context, dose.scheduledTime), locale)})',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurface,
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
            ),
          ],
        ),
      ),
    );
  }
}
