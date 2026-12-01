import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/dose_tile.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

enum TimeOfDayGroup { morning, afternoon, evening, night }

TimeOfDayGroup getTimeOfDayGroup(String timeString) {
  final parts = timeString.split(':');
  if (parts.isEmpty) return TimeOfDayGroup.morning;
  final hour = int.tryParse(parts[0]) ?? 8;
  if (hour >= 5 && hour < 12) {
    return TimeOfDayGroup.morning;
  } else if (hour >= 12 && hour < 17) {
    return TimeOfDayGroup.afternoon;
  } else if (hour >= 17 && hour < 20) {
    return TimeOfDayGroup.evening;
  } else {
    return TimeOfDayGroup.night;
  }
}

class MedicineListScreen extends ConsumerStatefulWidget {
  const MedicineListScreen({super.key});

  @override
  ConsumerState<MedicineListScreen> createState() => _MedicineListScreenState();
}

class _MedicineListScreenState extends ConsumerState<MedicineListScreen>
    with WidgetsBindingObserver {
  bool _canExactAlarms = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkExactAlarmPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkExactAlarmPermission();
      ref.read(todayDosesProvider.notifier).refresh();
      ref.read(weeklyAdherenceProvider.notifier).refresh();
    }
  }

  Future<void> _checkExactAlarmPermission() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final canExact = await ref
            .read(reminderSchedulerProvider)
            .canScheduleExactAlarms();
        if (mounted && canExact != _canExactAlarms) {
          setState(() {
            _canExactAlarms = canExact;
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _confirmDeactivation(
    BuildContext context,
    MedicineModel medicine,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            l10n?.deactivateMedicineTitle ?? 'Deactivate Medicine',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            l10n?.deactivateMedicineConfirm(medicine.name) ??
                'Are you sure you want to deactivate ${medicine.name}? Future reminders will be stopped.',
            style: const TextStyle(fontSize: 16),
          ),
          actions: [
            TextButton(
              key: const Key('deactivate_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n?.cancel ?? 'Cancel'),
            ),
            FilledButton(
              key: const Key('deactivate_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                l10n?.deactivateMedicine ?? 'Deactivate',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await ref
            .read(medicineListProvider.notifier)
            .deactivateMedicine(medicine.id);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                l10n?.medicineDeactivated ??
                    'Medicine deactivated successfully',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${l10n?.deactivateFailed ?? "Failed to deactivate medicine"}: $e',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  Widget _buildExactAlarmWarning(BuildContext context, ThemeData theme) {
    return Container(
      key: const Key('exact_alarm_warning_banner'),
      margin: const EdgeInsets.only(left: 20, right: 20, top: 16, bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.alarm_off_rounded,
            color: theme.colorScheme.error,
            size: 26,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exact Alarms Disabled',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Reminders may be delayed by system battery saving. Enable exact alarms in Settings for precise reminder times.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton.tonal(
                  key: const Key('open_exact_alarm_settings_button'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () async {
                    await ref
                        .read(reminderSchedulerProvider)
                        .openExactAlarmSettings();
                    await _checkExactAlarmPermission();
                  },
                  child: const Text('Open Settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeGroupSection({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color color,
    required List<DoseLogModel> doses,
  }) {
    if (doses.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer.withValues(
                    alpha: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${doses.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...doses.map((dose) => DoseTile(dose: dose)),
        ],
      ),
    );
  }

  Widget _buildTodayDosesSection(
    BuildContext context,
    AppLocalizations? l10n,
    ThemeData theme,
  ) {
    final todayDosesAsync = ref.watch(todayDosesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 22,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n?.todayScheduleTitle ?? "Today's Schedule",
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        todayDosesAsync.when(
          loading: () => Container(
            padding: const EdgeInsets.symmetric(vertical: 20),
            alignment: Alignment.center,
            child: const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (err, stack) => Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n?.todaysMedicinesError ??
                        "Could not load today's medicines",
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      ref.read(todayDosesProvider.notifier).refresh(),
                  child: Text(l10n?.retry ?? 'Retry'),
                ),
              ],
            ),
          ),
          data: (todayDoses) {
            if (todayDoses.doses.isEmpty) {
              return const SizedBox.shrink();
            }

            // Sort doses in chronological time order
            final sortedDoses = List<DoseLogModel>.from(todayDoses.doses)
              ..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));

            final morningDoses = sortedDoses
                .where(
                  (d) =>
                      getTimeOfDayGroup(d.scheduledTime) ==
                      TimeOfDayGroup.morning,
                )
                .toList();
            final afternoonDoses = sortedDoses
                .where(
                  (d) =>
                      getTimeOfDayGroup(d.scheduledTime) ==
                      TimeOfDayGroup.afternoon,
                )
                .toList();
            final eveningDoses = sortedDoses
                .where(
                  (d) =>
                      getTimeOfDayGroup(d.scheduledTime) ==
                      TimeOfDayGroup.evening,
                )
                .toList();
            final nightDoses = sortedDoses
                .where(
                  (d) =>
                      getTimeOfDayGroup(d.scheduledTime) ==
                      TimeOfDayGroup.night,
                )
                .toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTimeGroupSection(
                  context: context,
                  title: l10n?.timeGroupMorning ?? 'Morning',
                  icon: Icons.wb_sunny_outlined,
                  color: Colors.amber.shade700,
                  doses: morningDoses,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n?.timeGroupAfternoon ?? 'Afternoon',
                  icon: Icons.wb_sunny_rounded,
                  color: Colors.orange.shade700,
                  doses: afternoonDoses,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n?.timeGroupEvening ?? 'Evening',
                  icon: Icons.nights_stay_outlined,
                  color: Colors.indigo.shade600,
                  doses: eveningDoses,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n?.timeGroupNight ?? 'Night',
                  icon: Icons.bedtime_rounded,
                  color: Colors.deepPurple.shade600,
                  doses: nightDoses,
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMedicineCard(
    BuildContext context,
    MedicineModel med,
    AppLocalizations? l10n,
    ThemeData theme,
  ) {
    String frequencyDisplay;
    switch (med.frequency.toLowerCase()) {
      case 'once':
        frequencyDisplay = l10n?.freqOnce ?? 'Once daily';
        break;
      case 'twice':
        frequencyDisplay = l10n?.freqTwice ?? 'Twice daily';
        break;
      case 'thrice':
        frequencyDisplay = l10n?.freqThrice ?? 'Three times daily';
        break;
      case 'custom':
      default:
        frequencyDisplay = l10n?.freqCustom ?? med.frequency;
        break;
    }

    return Container(
      key: Key('medicine_card_${med.id}'),
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.medication_outlined,
                  color: theme.colorScheme.primary,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      med.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      med.dose,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit_medicine_button_${med.id}'),
                tooltip: l10n?.editMedicine ?? 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  try {
                    context.push('/medicine/edit', extra: med);
                  } catch (_) {}
                },
              ),
              IconButton(
                key: Key('deactivate_medicine_button_${med.id}'),
                tooltip: l10n?.deactivateMedicine ?? 'Deactivate',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: theme.colorScheme.error,
                ),
                onPressed: () => _confirmDeactivation(context, med),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.repeat_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                frequencyDisplay,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: med.times.map((timeStr) {
              final formatted = formatTimeStringToDisplay(context, timeStr);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.secondaryContainer.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.alarm,
                      size: 14,
                      color: theme.colorScheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      formatted,
                      style: TextStyle(
                        color: theme.colorScheme.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
          if (med.instructions != null && med.instructions!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.tertiary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    med.instructions!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${l10n?.startDateLabel ?? "Start Date"}: ${med.startDate}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              if (med.endDate != null) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 22),
                  child: Text(
                    '${l10n?.endDateLabel ?? "End"}: ${med.endDate}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolvedL10n = l10n ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final medicinesAsync = ref.watch(medicineListProvider);
    final todayDosesAsync = ref.watch(todayDosesProvider);
    final hasTodayDoses = todayDosesAsync.value?.doses.isNotEmpty == true;

    return Scaffold(
      appBar: AppTopBar(
        title: resolvedL10n.medicinesTitle,
        actions: [
          IconButton(
            key: const Key('view_adherence_button'),
            tooltip: resolvedL10n.weeklyAdherenceTitle,
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () {
              try {
                context.push('/medicines/adherence');
              } catch (_) {}
            },
          ),
          if (kDebugMode)
            IconButton(
              key: const Key('test_reminder_button'),
              tooltip: 'Test reminder (10s)',
              icon: const Icon(Icons.notification_add_outlined),
              onPressed: () async {
                final scheduler = ref.read(reminderSchedulerProvider);
                await scheduler.scheduleTestReminder();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Test reminder scheduled for 10 seconds from now',
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_medicine_fab'),
        onPressed: () {
          try {
            context.push('/medicine/add');
          } catch (_) {}
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(
          l10n?.addMedicine ?? 'Add Medicine',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!_canExactAlarms &&
                !kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android)
              _buildExactAlarmWarning(context, theme),
            Expanded(
              child: medicinesAsync.when(
                loading: () => Center(
                  key: const Key('medicine_list_loading'),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(
                        l10n?.loadingMedicines ?? 'Loading medicines...',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                error: (err, stack) => Center(
                  key: const Key('medicine_list_error'),
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 48,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n?.failedToLoadMedicines ??
                              'Failed to load medicines',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          err.toString(),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        FilledButton.tonalIcon(
                          key: const Key('medicine_list_retry_button'),
                          onPressed: () =>
                              ref.read(medicineListProvider.notifier).refresh(),
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(l10n?.retry ?? 'Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (medicines) {
                  if (medicines.isEmpty) {
                    return Center(
                      key: const Key('medicine_list_empty'),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer
                                    .withValues(alpha: 0.35),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.medication_liquid_outlined,
                                size: 64,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              l10n?.noMedicinesTitle ??
                                  'No medicines added yet',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n?.noMedicinesDesc ?? 'Add your medicines to get timely reminders and track your doses.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),
                            FilledButton.icon(
                              key: const Key('empty_add_medicine_button'),
                              onPressed: () {
                                try {
                                  context.push('/medicine/add');
                                } catch (_) {}
                              },
                              icon: const Icon(Icons.add_rounded),
                              label: Text(l10n?.addMedicine ?? 'Add Medicine'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    onRefresh: () async {
                      await Future.wait([
                        ref.read(medicineListProvider.notifier).refresh(),
                        ref.read(todayDosesProvider.notifier).refresh(),
                        ref.read(weeklyAdherenceProvider.notifier).refresh(),
                      ]);
                    },
                    child: ListView(
                      key: const Key('medicine_list_view'),
                      padding: const EdgeInsets.only(
                        left: 20,
                        right: 20,
                        top: 20,
                        bottom: 88, // Space for FAB
                      ),
                      children: [
                        if (hasTodayDoses) ...[
                          _buildTodayDosesSection(context, l10n, theme),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Icon(
                                Icons.medication_rounded,
                                size: 22,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n?.allMedicinesSectionTitle ??
                                      'My Medicine List',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                        ...medicines.map(
                          (med) =>
                              _buildMedicineCard(context, med, l10n, theme),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
