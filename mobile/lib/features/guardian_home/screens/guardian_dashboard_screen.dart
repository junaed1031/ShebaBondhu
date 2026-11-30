import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/features/family/providers/guardian_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/guardian_home/providers/guardian_dashboard_provider.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/alert_history.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/patient_medicine_status.dart';
import 'package:sheba_bondhu/features/guardian_home/widgets/patient_readings.dart';
import 'package:sheba_bondhu/features/medicine/widgets/adherence_chart.dart';
import 'package:sheba_bondhu/shared/widgets/coming_soon_screen.dart';
import 'package:url_launcher/url_launcher.dart';

typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

class GuardianDashboardScreen extends ConsumerStatefulWidget {
  final String patientId;
  final String? initialPatientName;
  final ExternalUrlLauncher? urlLauncher;

  const GuardianDashboardScreen({
    super.key,
    required this.patientId,
    this.initialPatientName,
    this.urlLauncher,
  });

  @override
  ConsumerState<GuardianDashboardScreen> createState() =>
      _GuardianDashboardScreenState();
}

class _GuardianDashboardScreenState
    extends ConsumerState<GuardianDashboardScreen>
    with WidgetsBindingObserver {
  bool _hasHandledAccessRemoved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshAll();
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      ref
          .read(guardianPatientStatusProvider(widget.patientId).notifier)
          .refresh(),
      ref
          .read(guardianPatientReadingsProvider(widget.patientId).notifier)
          .refresh(),
      ref
          .read(guardianPatientAlertsProvider(widget.patientId).notifier)
          .refresh(),
    ]);
  }

  void _handleAccessRemoved() {
    if (_hasHandledAccessRemoved || !mounted) return;
    _hasHandledAccessRemoved = true;

    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final message =
        l10n?.accessRemovedByPatient ?? 'Access removed by the patient';

    ref.read(patientListProvider.notifier).refresh();

    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/home');
      }
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _checkErrorForForbidden(Object? err) {
    if (isForbiddenError(err) && !_hasHandledAccessRemoved) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleAccessRemoved();
      });
    }
  }

  Future<void> _launchWhatsApp(String urlString) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final errorColor = Theme.of(context).colorScheme.error;
    final uri = Uri.tryParse(urlString);
    if (uri == null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.whatsappCannotOpen ??
                'Could not open WhatsApp on this device.',
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final launcher = widget.urlLauncher ??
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

    if (!opened && mounted) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n?.whatsappCannotOpen ??
                'Could not open WhatsApp on this device.',
          ),
          backgroundColor: errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openDoctorPlaceholder() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/guardian/doctors');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(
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

    // Refresh when a foreground missed_dose / dose_taken_late push arrives.
    ref.listen<int>(guardianPushRefreshProvider, (previous, next) {
      if (previous != next && mounted) {
        _refreshAll();
      }
    });

    // Listen for 403 across all three guardian dashboard providers.
    ref.listen<AsyncValue<GuardianPatientStatusModel>>(
      guardianPatientStatusProvider(widget.patientId),
      (previous, next) {
        if (next is AsyncError) {
          _checkErrorForForbidden(next.error);
        }
      },
    );
    ref.listen<AsyncValue<GuardianPatientReadingsData>>(
      guardianPatientReadingsProvider(widget.patientId),
      (previous, next) {
        if (next is AsyncError) {
          _checkErrorForForbidden(next.error);
        }
      },
    );
    ref.listen<AsyncValue<GuardianAlertsState>>(
      guardianPatientAlertsProvider(widget.patientId),
      (previous, next) {
        if (next is AsyncError) {
          _checkErrorForForbidden(next.error);
        } else if (next.value?.loadMoreError != null) {
          _checkErrorForForbidden(next.value!.loadMoreError);
        }
      },
    );

    final statusAsync =
        ref.watch(guardianPatientStatusProvider(widget.patientId));
    final readingsAsync =
        ref.watch(guardianPatientReadingsProvider(widget.patientId));
    final alertsAsync =
        ref.watch(guardianPatientAlertsProvider(widget.patientId));

    // Also inspect initial values in case an error already resolved before build.
    if (statusAsync is AsyncError) {
      _checkErrorForForbidden(statusAsync.error);
    }
    if (readingsAsync is AsyncError) {
      _checkErrorForForbidden(readingsAsync.error);
    }
    if (alertsAsync is AsyncError) {
      _checkErrorForForbidden(alertsAsync.error);
    } else if (alertsAsync.value?.loadMoreError != null) {
      _checkErrorForForbidden(alertsAsync.value!.loadMoreError);
    }

    final resolvedName = statusAsync.value?.patientName.isNotEmpty == true
        ? statusAsync.value!.patientName
        : (widget.initialPatientName?.isNotEmpty == true
            ? widget.initialPatientName!
            : null);

    final title = resolvedName != null
        ? (l10n?.patientDashboardTitle(resolvedName) ?? "$resolvedName's Health")
        : (l10n?.patientDashboardDefaultTitle ?? 'Patient Dashboard');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          key: const Key('guardian_dashboard_refresh_indicator'),
          onRefresh: _refreshAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            children: [
              // 1. Top Medicine Status, Quick Actions, Today's Doses, Weekly Adherence
              statusAsync.when(
                loading: () => Container(
                  key: const Key('guardian_status_loading'),
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  alignment: Alignment.center,
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(
                        l10n?.loadingPatientDashboard ??
                            'Loading patient dashboard...',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                error: (err, _) {
                  if (isForbiddenError(err)) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  return Container(
                    key: const Key('guardian_status_error'),
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: theme.colorScheme.error,
                          size: 40,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          l10n?.failedToLoadPatientDashboard ??
                              'Could not load patient status',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          key: const Key('guardian_status_retry_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(120, 48),
                          ),
                          onPressed: _refreshAll,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(l10n?.retry ?? 'Retry'),
                        ),
                      ],
                    ),
                  );
                },
                data: (status) {
                  final whatsappUrl = status.whatsappCallUrl?.trim();
                  final hasWhatsApp =
                      whatsappUrl != null && whatsappUrl.isNotEmpty;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PatientMedicineStatusCard(today: status.today),
                      const SizedBox(height: 14),

                      // Action buttons: Call on WhatsApp & Doctor
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: SizedBox(
                              height: 52,
                              child: FilledButton.icon(
                                key: const Key('guardian_whatsapp_call_button'),
                                onPressed: hasWhatsApp
                                    ? () => _launchWhatsApp(whatsappUrl)
                                    : null,
                                icon: const Icon(Icons.call_rounded, size: 22),
                                label: Text(
                                  l10n?.callOnWhatsApp ?? 'Call on WhatsApp',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 52,
                              child: OutlinedButton.icon(
                                key: const Key('guardian_doctor_button'),
                                onPressed: _openDoctorPlaceholder,
                                icon: const Icon(
                                  Icons.medical_services_outlined,
                                  size: 20,
                                ),
                                label: Text(
                                  l10n?.doctorButtonLabel ?? 'Doctor',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (!hasWhatsApp) ...[
                        const SizedBox(height: 6),
                        Text(
                          l10n?.whatsappUnavailableHint ??
                              'Patient has not added a phone number for WhatsApp.',
                          key: const Key('guardian_whatsapp_disabled_hint'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),
                      PatientTodayDosesCard(doses: status.today.doses),

                      const SizedBox(height: 16),
                      AdherenceChart(
                        adherenceOverride: AsyncValue.data(
                          status.toWeeklyAdherenceResponse(),
                        ),
                        onRetry: _refreshAll,
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 16),

              // 2. Latest Readings & Trend Charts (7 / 30 days)
              PatientReadingsSection(
                patientId: widget.patientId,
                status: statusAsync.value,
              ),

              const SizedBox(height: 16),

              // 3. Alert History with Pagination
              AlertHistorySection(
                patientId: widget.patientId,
                urlLauncher: widget.urlLauncher,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
