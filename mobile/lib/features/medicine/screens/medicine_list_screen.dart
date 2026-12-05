import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/notifications/reminder_scheduler.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/widgets/dose_tile.dart';
import 'package:sheba_bondhu/features/medicine/widgets/taken_time_sheet.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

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
  final String? initialTakenDoseId;

  const MedicineListScreen({super.key, this.initialTakenDoseId});

  @override
  ConsumerState<MedicineListScreen> createState() => _MedicineListScreenState();
}

class _MedicineListScreenState extends ConsumerState<MedicineListScreen>
    with WidgetsBindingObserver {
  bool _canExactAlarms = true;
  bool _isOpeningTakenSheet = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkExactAlarmPermission();
    _enqueueInitialTakenDoseIfPresent(widget.initialTakenDoseId);
  }

  @override
  void didUpdateWidget(covariant MedicineListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTakenDoseId != oldWidget.initialTakenDoseId) {
      _enqueueInitialTakenDoseIfPresent(widget.initialTakenDoseId);
    }
  }

  void _enqueueInitialTakenDoseIfPresent(String? doseId) {
    final trimmed = doseId?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(pendingTakenSheetDoseIdProvider.notifier).setPending(trimmed);
      });
    }
  }

  void _maybeOpenPendingTakenSheet(TodayDosesResponseModel? todayDoses) {
    final pendingId = ref.watch(pendingTakenSheetDoseIdProvider);
    if (pendingId == null || todayDoses == null || _isOpeningTakenSheet) {
      return;
    }

    DoseLogModel? targetDose;
    for (final dose in todayDoses.doses) {
      if (dose.id == pendingId) {
        targetDose = dose;
        break;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      ref.read(pendingTakenSheetDoseIdProvider.notifier).clear();
      if (targetDose == null) return;
      final now = ref.read(doseClockProvider)();
      if (resolveDoseButtonState(targetDose, now: now) !=
          DoseButtonState.available) {
        return;
      }
      _isOpeningTakenSheet = true;
      try {
        await handleDoseTakenFlow(
          context: context,
          ref: ref,
          dose: targetDose,
        );
      } finally {
        _isOpeningTakenSheet = false;
      }
    });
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

  void _openAddMedicine(BuildContext context) {
    try {
      context.push('/medicine/add');
    } catch (_) {}
  }

  void _openAdherence(BuildContext context) {
    try {
      context.push('/medicines/adherence');
    } catch (_) {}
  }

  Future<void> _confirmDeactivation(
    BuildContext context,
    MedicineModel medicine,
  ) async {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: Container(
            width: AppSpacing.xxl + AppSpacing.xl,
            height: AppSpacing.xxl + AppSpacing.xl,
            decoration: BoxDecoration(
              color: appColors.dangerContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              color: appColors.danger,
              size: 28,
            ),
          ),
          title: Text(l10n.deactivateMedicineTitle),
          content: Text(
            l10n.deactivateMedicineConfirm(medicine.name),
            textAlign: TextAlign.center,
          ),
          actions: [
            TextButton(
              key: const Key('deactivate_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('deactivate_confirm_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                backgroundColor: appColors.danger,
                foregroundColor: appColors.onDanger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.deactivateMedicine),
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
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.medicineDeactivated)));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${l10n.deactivateFailed}: $e',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: appColors.onDanger,
                ),
              ),
              backgroundColor: appColors.danger,
            ),
          );
        }
      }
    }
  }

  Widget _buildExactAlarmWarning(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final appColors = AppColors.of(context);

    return Container(
      key: const Key('exact_alarm_warning_banner'),
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: appColors.warningContainer,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: appColors.warning.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.alarm_off_rounded,
            color: appColors.onWarningContainer,
            size: 24,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.exactAlarmsDisabledTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: appColors.onWarningContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  l10n.exactAlarmsDisabledDesc,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: appColors.onWarningContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton.tonalIcon(
                  key: const Key('open_exact_alarm_settings_button'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () async {
                    await ref
                        .read(reminderSchedulerProvider)
                        .openExactAlarmSettings();
                    await _checkExactAlarmPermission();
                  },
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: Text(l10n.openSettings),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdherenceLinkCard(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final locale = l10n.localeName;
    final adherenceAsync = ref.watch(weeklyAdherenceProvider);
    final avgPct = adherenceAsync.value?.averagePct;

    StatusChip? pctChip;
    if (avgPct != null) {
      final StatusChipVariant variant;
      if (avgPct >= 80) {
        variant = StatusChipVariant.success;
      } else if (avgPct >= 50) {
        variant = StatusChipVariant.warning;
      } else {
        variant = StatusChipVariant.danger;
      }
      pctChip = StatusChip(
        label: localizeDigits('${avgPct.round()}%', locale),
        variant: variant,
      );
    }

    final subtitle = avgPct != null
        ? l10n.weeklyAdherenceAverage(
            localizeDigits(avgPct.toStringAsFixed(0), locale),
          )
        : l10n.viewWeeklyAdherenceSub;

    return AppCard(
      key: const Key('adherence_summary_link_card'),
      onTap: () => _openAdherence(context),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.65),
              borderRadius: AppRadius.buttonBorder,
            ),
            child: Icon(
              Icons.insights_rounded,
              color: colorScheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.weeklyAdherenceTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (pctChip != null) ...[
            const SizedBox(width: AppSpacing.sm),
            pctChip,
          ],
          const SizedBox(width: AppSpacing.xs),
          Icon(
            Icons.chevron_right_rounded,
            color: colorScheme.onSurfaceVariant,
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
    required String locale,
  }) {
    if (doses.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.xs),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: AppRadius.chipBorder,
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.65),
                  borderRadius: AppRadius.chipBorder,
                ),
                child: Text(
                  localizeDigits('${doses.length}', locale),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSecondaryContainer,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...doses.map((dose) => DoseTile(dose: dose)),
        ],
      ),
    );
  }

  Widget _buildTodayDosesSection(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final locale = l10n.localeName;
    final todayDosesAsync = ref.watch(todayDosesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.todayScheduleTitle,
          icon: Icons.calendar_today_rounded,
        ),
        const SizedBox(height: AppSpacing.md),
        todayDosesAsync.when(
          loading: () => LoadingView(
            message: l10n.todaysMedicinesLoading,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          ),
          error: (err, stack) => AppCard(
            child: ErrorStateView(
              message: l10n.todaysMedicinesError,
              onRetry: () => ref.read(todayDosesProvider.notifier).refresh(),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            ),
          ),
          data: (todayDoses) {
            if (todayDoses.doses.isEmpty) {
              return const SizedBox.shrink();
            }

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
                  title: l10n.timeGroupMorning,
                  icon: Icons.wb_sunny_outlined,
                  color: appColors.warning,
                  doses: morningDoses,
                  locale: locale,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n.timeGroupAfternoon,
                  icon: Icons.wb_sunny_rounded,
                  color: colorScheme.primary,
                  doses: afternoonDoses,
                  locale: locale,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n.timeGroupEvening,
                  icon: Icons.nights_stay_outlined,
                  color: appColors.info,
                  doses: eveningDoses,
                  locale: locale,
                ),
                _buildTimeGroupSection(
                  context: context,
                  title: l10n.timeGroupNight,
                  icon: Icons.bedtime_rounded,
                  color: colorScheme.tertiary,
                  doses: nightDoses,
                  locale: locale,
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
    AppLocalizations l10n,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = l10n.localeName;

    final String frequencyDisplay;
    switch (med.frequency.toLowerCase()) {
      case 'once':
        frequencyDisplay = l10n.freqOnce;
        break;
      case 'twice':
        frequencyDisplay = l10n.freqTwice;
        break;
      case 'thrice':
        frequencyDisplay = l10n.freqThrice;
        break;
      case 'custom':
      default:
        frequencyDisplay = l10n.freqCustom;
        break;
    }

    return AppCard(
      key: Key('medicine_card_${med.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      backgroundColor: med.isActive
          ? null
          : (isDark
                ? colorScheme.surfaceContainerLow
                : colorScheme.surfaceContainer),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color:
                      (med.isActive
                              ? colorScheme.primaryContainer
                              : colorScheme.surfaceContainerHighest)
                          .withValues(alpha: 0.65),
                  borderRadius: AppRadius.buttonBorder,
                ),
                child: Icon(
                  Icons.medication_outlined,
                  color: med.isActive
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(med.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      med.dose,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: med.isActive
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: Key('edit_medicine_button_${med.id}'),
                tooltip: l10n.editMedicine,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  try {
                    context.push('/medicine/edit', extra: med);
                  } catch (_) {}
                },
              ),
              IconButton(
                key: Key('deactivate_medicine_button_${med.id}'),
                tooltip: l10n.deactivateMedicine,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: appColors.danger,
                ),
                onPressed: () => _confirmDeactivation(context, med),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Icon(
                Icons.repeat_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  frequencyDisplay,
                  style: theme.textTheme.labelLarge,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                fit: FlexFit.loose,
                child: StatusChip(
                  label: med.isActive
                      ? l10n.medicineActive
                      : l10n.medicineInactive,
                  variant: med.isActive
                      ? StatusChipVariant.success
                      : StatusChipVariant.neutral,
                  icon: med.isActive
                      ? Icons.check_circle_outline_rounded
                      : Icons.pause_circle_outline_rounded,
                ),
              ),
            ],
          ),
          if (med.times.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: med.times.map((timeStr) {
                final formatted = localizeDigits(
                  formatTimeStringToDisplay(context, timeStr),
                  locale,
                );
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: AppRadius.chipBorder,
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.alarm_rounded,
                        size: 14,
                        color: colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          formatted,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
          if (med.instructions != null && med.instructions!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: colorScheme.tertiary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    med.instructions!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 15,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      '${l10n.startDateLabel}: ${localizeDigits(med.startDate, locale)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ],
              ),
              if (med.endDate != null && med.endDate!.isNotEmpty)
                Text(
                  '${l10n.endDateShortLabel}: ${localizeDigits(med.endDate!, locale)}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final medicinesAsync = ref.watch(medicineListProvider);
    final todayDosesAsync = ref.watch(todayDosesProvider);
    final hasTodayDoses = todayDosesAsync.value?.doses.isNotEmpty == true;
    _maybeOpenPendingTakenSheet(todayDosesAsync.value);

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.medicinesTitle,
        actions: [
          IconButton(
            key: const Key('view_adherence_button'),
            tooltip: l10n.weeklyAdherenceTitle,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => _openAdherence(context),
          ),
          if (kDebugMode)
            IconButton(
              key: const Key('test_reminder_button'),
              tooltip: l10n.testReminderTooltip,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.notification_add_outlined),
              onPressed: () async {
                final scheduler = ref.read(reminderSchedulerProvider);
                await scheduler.scheduleTestReminder();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.testReminderScheduled)),
                  );
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_medicine_fab'),
        onPressed: () => _openAddMedicine(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(l10n.addMedicine),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!_canExactAlarms &&
                !kIsWeb &&
                defaultTargetPlatform == TargetPlatform.android)
              _buildExactAlarmWarning(context, l10n, theme),
            Expanded(
              child: medicinesAsync.when(
                loading: () => LoadingView(
                  key: const Key('medicine_list_loading'),
                  message: l10n.loadingMedicines,
                ),
                error: (err, stack) => ErrorStateView(
                  key: const Key('medicine_list_error'),
                  message: l10n.failedToLoadMedicines,
                  retryButtonKey: const Key('medicine_list_retry_button'),
                  onRetry: () =>
                      ref.read(medicineListProvider.notifier).refresh(),
                ),
                data: (medicines) {
                  if (medicines.isEmpty) {
                    return Center(
                      key: const Key('medicine_list_empty'),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.xxl * 2,
                        ),
                        child: EmptyStateView(
                          icon: Icons.medication_liquid_outlined,
                          title: l10n.noMedicinesTitle,
                          message: l10n.noMedicinesDesc,
                          actionLabel: l10n.addMedicine,
                          actionIcon: Icons.add_rounded,
                          actionButtonKey: const Key(
                            'empty_add_medicine_button',
                          ),
                          onAction: () => _openAddMedicine(context),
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
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xxl * 3,
                      ),
                      children: [
                        _buildAdherenceLinkCard(context, l10n, theme),
                        const SizedBox(height: AppSpacing.xl),
                        if (hasTodayDoses) ...[
                          _buildTodayDosesSection(context, l10n, theme),
                          const SizedBox(height: AppSpacing.lg),
                        ],
                        SectionHeader(
                          title: l10n.allMedicinesSectionTitle,
                          icon: Icons.medication_outlined,
                        ),
                        const SizedBox(height: AppSpacing.md),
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
