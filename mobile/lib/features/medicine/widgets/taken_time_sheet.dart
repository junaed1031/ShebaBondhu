import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/medicine/data/dose_tracking_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';

typedef TakenTimePicker = Future<TimeOfDay?> Function(
  BuildContext context,
  TimeOfDay initialTime,
);

/// Opens the "When did you take it?" bottom sheet and returns an ISO 8601
/// `taken_at` timestamp string if confirmed, or null if dismissed.
Future<String?> showTakenTimeSheet({
  required BuildContext context,
  required DoseLogModel dose,
  required DateTime now,
  TakenTimePicker? timePicker,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      return _TakenTimeBottomSheet(
        dose: dose,
        now: now,
        timePicker: timePicker,
      );
    },
  );
}

class _TakenTimeBottomSheet extends StatefulWidget {
  final DoseLogModel dose;
  final DateTime now;
  final TakenTimePicker? timePicker;

  const _TakenTimeBottomSheet({
    required this.dose,
    required this.now,
    this.timePicker,
  });

  @override
  State<_TakenTimeBottomSheet> createState() => _TakenTimeBottomSheetState();
}

class _TakenTimeBottomSheetState extends State<_TakenTimeBottomSheet> {
  TakenTimeChoice _choice = TakenTimeChoice.justNow;
  TimeOfDay? _customTime;
  String? _validationError;

  DateTime? get _scheduledDt => resolveDoseScheduledDateTime(
        widget.dose,
        referenceNow: widget.now,
      );

  DateTime get _earliestAllowed {
    final fromApi = resolveDoseAvailableFrom(widget.dose);
    if (fromApi != null) return fromApi;
    return DateTime(widget.now.year, widget.now.month, widget.now.day, 0, 0);
  }

  bool get _isScheduledOptionAllowed {
    final sched = _scheduledDt;
    if (sched == null) return false;
    final schedMinute = DateTime(
      sched.year,
      sched.month,
      sched.day,
      sched.hour,
      sched.minute,
    );
    final nowMinute = DateTime(
      widget.now.year,
      widget.now.month,
      widget.now.day,
      widget.now.hour,
      widget.now.minute,
    );
    return !schedMinute.isAfter(nowMinute);
  }

  TimeOfDay _clampTimeToAllowedRange(TimeOfDay picked) {
    final base = _scheduledDt ?? widget.now;
    final candidate = DateTime(
      base.year,
      base.month,
      base.day,
      picked.hour,
      picked.minute,
    );
    if (candidate.isBefore(_earliestAllowed)) {
      return TimeOfDay(
        hour: _earliestAllowed.hour,
        minute: _earliestAllowed.minute,
      );
    }
    if (candidate.isAfter(widget.now)) {
      return TimeOfDay(hour: widget.now.hour, minute: widget.now.minute);
    }
    return picked;
  }

  String? _computeValidationError(AppLocalizations l10n) {
    if (_choice != TakenTimeChoice.anotherTime) return null;
    final candidate = resolveTakenDateTimeForChoice(
      choice: TakenTimeChoice.anotherTime,
      dose: widget.dose,
      now: widget.now,
      customTime: _customTime ??
          TimeOfDay(hour: widget.now.hour, minute: widget.now.minute),
    );
    return validateCustomTakenTime(
      candidate: candidate,
      earliestAllowed: _earliestAllowed,
      now: widget.now,
      l10n: l10n,
    );
  }

  Future<void> _pickCustomTime(AppLocalizations l10n) async {
    final initial = _customTime ??
        _clampTimeToAllowedRange(
          TimeOfDay(hour: widget.now.hour, minute: widget.now.minute),
        );
    final picked = widget.timePicker != null
        ? await widget.timePicker!(context, initial)
        : await showAppTimePicker(
            context: context,
            initialTime: initial,
          );
    if (!mounted || picked == null) return;

    final candidate = resolveTakenDateTimeForChoice(
      choice: TakenTimeChoice.anotherTime,
      dose: widget.dose,
      now: widget.now,
      customTime: picked,
    );
    final err = validateCustomTakenTime(
      candidate: candidate,
      earliestAllowed: _earliestAllowed,
      now: widget.now,
      l10n: l10n,
    );

    setState(() {
      _choice = TakenTimeChoice.anotherTime;
      _customTime = picked;
      _validationError = err;
    });
  }

  void _confirm(AppLocalizations l10n) {
    final err = _computeValidationError(l10n);
    if (err != null) {
      setState(() {
        _validationError = err;
      });
      return;
    }

    final selectedDt = resolveTakenDateTimeForChoice(
      choice: _choice,
      dose: widget.dose,
      now: widget.now,
      customTime: _customTime,
    );
    Navigator.of(context).pop(formatDoseIsoTimestamp(selectedDt));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final locale = l10n.localeName;

    final scheduledDisplay = formatDoseScheduleTime(
      widget.dose.scheduledTime,
      locale: locale,
    );
    final earliestDisplay = formatDoseClockTime(
      _earliestAllowed,
      locale: locale,
    );
    final nowDisplay = formatDoseClockTime(widget.now, locale: locale);

    final activeCustomTime = _customTime ??
        _clampTimeToAllowedRange(
          TimeOfDay(hour: widget.now.hour, minute: widget.now.minute),
        );
    final customDateTime = resolveTakenDateTimeForChoice(
      choice: TakenTimeChoice.anotherTime,
      dose: widget.dose,
      now: widget.now,
      customTime: activeCustomTime,
    );
    final customTimeDisplay = formatDoseClockTime(
      customDateTime,
      locale: locale,
    );

    final canConfirm =
        _choice != TakenTimeChoice.anotherTime || _validationError == null;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.doseTakenSheetTitle,
              key: const Key('taken_sheet_title'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              widget.dose.medicineName,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            _ChoiceOptionTile(
              tileKey: const Key('taken_choice_just_now'),
              selected: _choice == TakenTimeChoice.justNow,
              title: l10n.doseTakenChoiceJustNow,
              subtitle: nowDisplay,
              enabled: true,
              onTap: () {
                setState(() {
                  _choice = TakenTimeChoice.justNow;
                  _validationError = null;
                });
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            _ChoiceOptionTile(
              tileKey: const Key('taken_choice_scheduled'),
              selected: _choice == TakenTimeChoice.scheduledTime,
              title: l10n.doseTakenChoiceScheduled(scheduledDisplay),
              enabled: _isScheduledOptionAllowed,
              onTap: _isScheduledOptionAllowed
                  ? () {
                      setState(() {
                        _choice = TakenTimeChoice.scheduledTime;
                        _validationError = null;
                      });
                    }
                  : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            _ChoiceOptionTile(
              tileKey: const Key('taken_choice_another'),
              selected: _choice == TakenTimeChoice.anotherTime,
              title: l10n.doseTakenChoiceAnother,
              enabled: true,
              onTap: () {
                setState(() {
                  _choice = TakenTimeChoice.anotherTime;
                  _customTime ??= _clampTimeToAllowedRange(
                    TimeOfDay(hour: widget.now.hour, minute: widget.now.minute),
                  );
                  _validationError = _computeValidationError(l10n);
                });
              },
            ),
            if (_choice == TakenTimeChoice.anotherTime) ...[
              const SizedBox(height: AppSpacing.sm),
              Padding(
                padding: const EdgeInsets.only(left: AppSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('taken_sheet_pick_time_button'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      onPressed: () => _pickCustomTime(l10n),
                      icon: const Icon(Icons.access_time_rounded),
                      label: Text(
                        '${l10n.doseTakenSelectTime}: $customTimeDisplay',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      l10n.doseTakenAllowedRangeHint(
                        earliestDisplay,
                        nowDisplay,
                      ),
                      key: const Key('taken_sheet_range_hint'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (_validationError != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        _validationError!,
                        key: const Key('taken_sheet_validation_error'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: appColors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('taken_sheet_cancel_button'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('taken_sheet_confirm_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      backgroundColor: appColors.success,
                      foregroundColor: appColors.onSuccess,
                    ),
                    onPressed: canConfirm ? () => _confirm(l10n) : null,
                    child: Text(l10n.confirm),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceOptionTile extends StatelessWidget {
  final Key tileKey;
  final bool selected;
  final String title;
  final String? subtitle;
  final bool enabled;
  final VoidCallback? onTap;

  const _ChoiceOptionTile({
    required this.tileKey,
    required this.selected,
    required this.title,
    this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      selected: selected,
      enabled: enabled,
      button: true,
      child: InkWell(
        key: tileKey,
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.buttonBorder,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.45)
                : colorScheme.surfaceContainerLow,
            borderRadius: AppRadius.buttonBorder,
            border: Border.all(
              color: selected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(
                      alpha: enabled ? 0.8 : 0.4,
                    ),
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 24,
                color: !enabled
                    ? colorScheme.onSurface.withValues(alpha: 0.38)
                    : (selected
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: !enabled
                            ? colorScheme.onSurface.withValues(alpha: 0.38)
                            : colorScheme.onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: !enabled
                              ? colorScheme.onSurface.withValues(alpha: 0.38)
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Runs the Taken bottom sheet -> POST /medicines/doses -> 10s Undo SnackBar flow.
Future<void> handleDoseTakenFlow({
  required BuildContext context,
  required WidgetRef ref,
  required DoseLogModel dose,
  Future<void> Function(String? takenAt)? customOnTaken,
  TakenTimePicker? timePicker,
}) async {
  final l10n =
      AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
  final messenger = ScaffoldMessenger.of(context);
  final theme = Theme.of(context);
  final appColors = AppColors.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final now = container.read(doseClockProvider)();

  final takenAtIso = await showTakenTimeSheet(
    context: context,
    dose: dose,
    now: now,
    timePicker: timePicker,
  );
  if (takenAtIso == null) return;

  try {
    if (customOnTaken != null) {
      await customOnTaken(takenAtIso);
    } else {
      await container
          .read(todayDosesProvider.notifier)
          .recordDose(dose.id, takenAt: takenAtIso);
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.doseMarkedTakenSnackbar),
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: l10n.undoAction,
          onPressed: () {
            _performDoseUndo(
              container: container,
              messenger: messenger,
              theme: theme,
              appColors: appColors,
              l10n: l10n,
              doseId: dose.id,
            );
          },
        ),
      ),
    );
  } catch (e) {
    final errorMsg = _friendlyRecordDoseError(e, l10n);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          errorMsg,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: appColors.onDanger,
          ),
        ),
        backgroundColor: appColors.danger,
      ),
    );
  }
}

/// Prompts the user to confirm marking a taken dose as not taken, then calls undo.
Future<void> handleDoseUndoWithConfirmation({
  required BuildContext context,
  required WidgetRef ref,
  required DoseLogModel dose,
}) async {
  final l10n =
      AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
  final messenger = ScaffoldMessenger.of(context);
  final theme = Theme.of(context);
  final appColors = AppColors.of(context);
  final container = ProviderScope.containerOf(context, listen: false);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(l10n.doseUndoConfirmTitle),
        content: Text(l10n.doseUndoConfirmMessage(dose.medicineName)),
        actions: [
          TextButton(
            key: const Key('dose_undo_cancel_button'),
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('dose_undo_confirm_button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: appColors.danger,
              foregroundColor: appColors.onDanger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.doseMarkAsNotTaken),
          ),
        ],
      );
    },
  );

  if (confirmed == true) {
    await _performDoseUndo(
      container: container,
      messenger: messenger,
      theme: theme,
      appColors: appColors,
      l10n: l10n,
      doseId: dose.id,
    );
  }
}

Future<void> _performDoseUndo({
  required ProviderContainer container,
  required ScaffoldMessengerState messenger,
  required ThemeData theme,
  required AppColors appColors,
  required AppLocalizations l10n,
  required String doseId,
}) async {
  try {
    await container.read(todayDosesProvider.notifier).undoDose(doseId);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.doseMarkedNotTaken),
        duration: const Duration(seconds: 3),
      ),
    );
  } catch (e) {
    final msg = _friendlyUndoDoseError(e, l10n);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: appColors.onDanger,
          ),
        ),
        backgroundColor: appColors.danger,
      ),
    );
  }
}

String _friendlyRecordDoseError(Object error, AppLocalizations l10n) {
  if (error is ApiException) {
    if (error.code == 'TOO_EARLY') {
      final rawAvailable = error.details['available_from']?.toString();
      final dt = parseDoseTimestamp(rawAvailable);
      if (dt != null) {
        return l10n.doseErrorTooEarlyWithTime(
          formatDoseClockTime(dt, locale: l10n.localeName),
        );
      }
      return l10n.doseErrorTooEarly;
    }
    if (error.code == 'FUTURE_TIME') {
      return l10n.doseErrorFutureTime;
    }
  }
  return l10n.doseMarkFailed;
}

String _friendlyUndoDoseError(Object error, AppLocalizations l10n) {
  if (error is ApiException && error.code == 'UNDO_LIMIT') {
    return l10n.doseErrorUndoLimit;
  }
  return l10n.doseUndoFailed;
}
