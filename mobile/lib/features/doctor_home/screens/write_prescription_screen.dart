import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

class _PrescriptionRowState {
  final int id;
  final TextEditingController medicineNameController;
  final TextEditingController doseController;
  final TextEditingController freqNoteController;
  final TextEditingController instructionsController;
  final TextEditingController durationController;
  bool useExactTimes;
  List<String> times;

  _PrescriptionRowState({required this.id})
      : medicineNameController = TextEditingController(),
        doseController = TextEditingController(),
        freqNoteController = TextEditingController(),
        instructionsController = TextEditingController(),
        durationController = TextEditingController(),
        useExactTimes = true,
        times = <String>['08:00'];

  PrescriptionItemDraft toDraft() {
    return PrescriptionItemDraft(
      medicineName: medicineNameController.text,
      doseText: doseController.text,
      useExactTimes: useExactTimes,
      times: List<String>.from(times),
      frequencyNote: freqNoteController.text,
      instructions: instructionsController.text,
      durationDaysText: durationController.text,
    );
  }

  void dispose() {
    medicineNameController.dispose();
    doseController.dispose();
    freqNoteController.dispose();
    instructionsController.dispose();
    durationController.dispose();
  }
}

class WritePrescriptionScreen extends ConsumerStatefulWidget {
  final String appointmentId;
  final AppointmentModel? initialAppointment;

  const WritePrescriptionScreen({
    super.key,
    required this.appointmentId,
    this.initialAppointment,
  });

  @override
  ConsumerState<WritePrescriptionScreen> createState() =>
      _WritePrescriptionScreenState();
}

class _WritePrescriptionScreenState
    extends ConsumerState<WritePrescriptionScreen> {
  final List<_PrescriptionRowState> _rows = <_PrescriptionRowState>[];
  final TextEditingController _doctorNoteController = TextEditingController();
  int _nextRowId = 1;
  bool _showSummary = false;
  bool _isSubmitting = false;
  PrescriptionFormValidationResult? _validationResult;

  @override
  void initState() {
    super.initState();
    _rows.add(_PrescriptionRowState(id: _nextRowId++));
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    _doctorNoteController.dispose();
    super.dispose();
  }

  void _addRow() {
    if (_rows.length >= kMaxPrescriptionItems) return;
    setState(() {
      _rows.add(_PrescriptionRowState(id: _nextRowId++));
      _validationResult = null;
    });
  }

  void _removeRow(int index) {
    if (_rows.length <= 1 || index < 0 || index >= _rows.length) return;
    setState(() {
      final removed = _rows.removeAt(index);
      removed.dispose();
      _validationResult = null;
    });
  }

  Future<void> _addTimeToRow(int index) async {
    final row = _rows[index];
    final initial = row.times.isNotEmpty
        ? storageStringToTimeOfDay(row.times.last)
        : const TimeOfDay(hour: 8, minute: 0);
    final picked = await showAppTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;
    final formatted = timeOfDayToStorageString(picked);
    if (!row.times.contains(formatted)) {
      setState(() {
        row.times.add(formatted);
        _validationResult = null;
      });
    }
  }

  void _removeTimeFromRow(int index, String time) {
    setState(() {
      _rows[index].times.remove(time);
      _validationResult = null;
    });
  }

  List<PrescriptionItemDraft> _buildDrafts() {
    return _rows.map((r) => r.toDraft()).toList();
  }

  void _onReviewPressed(AppLocalizations l10n) {
    final drafts = _buildDrafts();
    final result = validatePrescriptionDrafts(
      drafts,
      doctorNote: _doctorNoteController.text,
    );
    if (!result.isValid) {
      setState(() {
        _validationResult = result;
      });
      return;
    }
    setState(() {
      _validationResult = null;
      _showSummary = true;
    });
  }

  Future<void> _sendPrescription(AppLocalizations l10n) async {
    if (_isSubmitting) return;
    final drafts = _buildDrafts();
    final validation = validatePrescriptionDrafts(
      drafts,
      doctorNote: _doctorNoteController.text,
    );
    if (!validation.isValid) {
      setState(() {
        _validationResult = validation;
        _showSummary = false;
      });
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final payload = PrescriptionCreatePayload(
        items: drafts.map((d) => d.toPayload()).toList(),
        doctorNote: _doctorNoteController.text.trim().isEmpty
            ? null
            : _doctorNoteController.text.trim(),
      );
      await ref.read(prescriptionRepositoryProvider).createPrescription(
            widget.appointmentId,
            payload,
          );
      if (!mounted) return;
      ref.invalidate(prescriptionListProvider);
      ref.invalidate(appointmentDetailProvider(widget.appointmentId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.doctorPrescriptionSendSuccess)),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            mapDoctorAppointmentError(e, l10n),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _itemErrorText(
    List<PrescriptionItemError> errors,
    AppLocalizations l10n,
  ) {
    if (errors.contains(PrescriptionItemError.missingMedicineName)) {
      return l10n.doctorPrescriptionErrorMedicineRequired;
    }
    if (errors.contains(PrescriptionItemError.missingSchedule)) {
      return l10n.doctorPrescriptionErrorScheduleRequired;
    }
    if (errors.contains(PrescriptionItemError.invalidDurationDays)) {
      return l10n.doctorPrescriptionErrorDurationInvalid;
    }
    return l10n.doctorErrorValidationFailed;
  }

  Widget _buildFormView(
    BuildContext context,
    AppLocalizations l10n,
    String locale,
    ThemeData theme,
  ) {
    final colorScheme = theme.colorScheme;
    final atMaxItems = _rows.length >= kMaxPrescriptionItems;
    final formErrors = _validationResult?.formErrors ?? const [];
    final itemErrorsMap = _validationResult?.itemErrors ?? const {};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        if (formErrors.contains(PrescriptionFormError.tooManyItems)) ...[
          Container(
            key: const Key('prescription_form_max_items_error'),
            padding: const EdgeInsets.all(AppSpacing.md),
            margin: const EdgeInsets.only(bottom: AppSpacing.md),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: AppRadius.buttonBorder,
            ),
            child: Text(
              l10n.doctorPrescriptionErrorMaxItems,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        for (var i = 0; i < _rows.length; i++) ...[
          _buildItemCard(
            index: i,
            row: _rows[i],
            errors: itemErrorsMap[i] ?? const [],
            l10n: l10n,
            locale: locale,
            theme: theme,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        SizedBox(
          height: 54,
          child: OutlinedButton.icon(
            key: const Key('prescription_add_item_button'),
            onPressed: atMaxItems ? null : _addRow,
            icon: const Icon(Icons.add_rounded),
            label: Text(l10n.doctorPrescriptionAddMedicineButton),
          ),
        ),
        if (atMaxItems) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.doctorPrescriptionMaxItemsNotice,
            key: const Key('prescription_max_items_notice'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        AppCard(
          child: TextField(
            key: const Key('prescription_doctor_note_field'),
            controller: _doctorNoteController,
            maxLength: kMaxDoctorNoteLength,
            maxLines: 3,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.doctorPrescriptionNoteLabel,
              hintText: l10n.doctorPrescriptionNoteHint,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        SizedBox(
          height: 56,
          child: FilledButton.icon(
            key: const Key('prescription_review_button'),
            onPressed: () => _onReviewPressed(l10n),
            icon: const Icon(Icons.preview_outlined),
            label: Text(l10n.doctorPrescriptionReviewButton),
          ),
        ),
        ],
      ),
    );
  }

  Widget _buildItemCard({
    required int index,
    required _PrescriptionRowState row,
    required List<PrescriptionItemError> errors,
    required AppLocalizations l10n,
    required String locale,
    required ThemeData theme,
  }) {
    final colorScheme = theme.colorScheme;
    final hasMedError =
        errors.contains(PrescriptionItemError.missingMedicineName) ||
            errors.contains(PrescriptionItemError.medicineNameTooLong);
    final hasScheduleError =
        errors.contains(PrescriptionItemError.missingSchedule) ||
            errors.contains(PrescriptionItemError.frequencyNoteTooLong);
    final hasDurationError =
        errors.contains(PrescriptionItemError.invalidDurationDays);

    return AppCard(
      key: Key('prescription_item_row_$index'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.doctorPrescriptionMedicineItemHeader(
                    localizeDigits('${index + 1}', locale),
                  ),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (_rows.length > 1)
                IconButton(
                  key: Key('prescription_remove_item_$index'),
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: Icon(Icons.delete_outline_rounded,
                      color: colorScheme.error),
                  tooltip: l10n.remove,
                  onPressed: () => _removeRow(index),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: Key('prescription_med_name_$index'),
            controller: row.medicineNameController,
            maxLength: kMaxMedicineNameLength,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.doctorPrescriptionMedicineNameLabel,
              hintText: l10n.doctorPrescriptionMedicineNameHint,
              errorText: hasMedError
                  ? l10n.doctorPrescriptionErrorMedicineRequired
                  : null,
            ),
            onChanged: (_) {
              if (_validationResult != null) {
                setState(() => _validationResult = null);
              }
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: Key('prescription_dose_$index'),
            controller: row.doseController,
            maxLength: kMaxDoseTextLength,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.doctorPrescriptionDoseLabel,
              hintText: l10n.doctorPrescriptionDoseHint,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(0, 48),
            ),
            segments: [
              ButtonSegment<bool>(
                value: true,
                label: Text(
                  l10n.doctorPrescriptionScheduleTimesMode,
                  key: Key('prescription_mode_times_$index'),
                ),
              ),
              ButtonSegment<bool>(
                value: false,
                label: Text(
                  l10n.doctorPrescriptionScheduleFreqMode,
                  key: Key('prescription_mode_freq_$index'),
                ),
              ),
            ],
            selected: <bool>{row.useExactTimes},
            onSelectionChanged: (sel) {
              if (sel.isEmpty) return;
              setState(() {
                row.useExactTimes = sel.first;
                _validationResult = null;
              });
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (row.useExactTimes) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final t in row.times)
                  InputChip(
                    key: Key('prescription_time_chip_${index}_$t'),
                    label: Text(
                      formatStorageTime(t, locale: locale),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onDeleted: () => _removeTimeFromRow(index, t),
                  ),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: Key('prescription_add_time_$index'),
                    onPressed: () => _addTimeToRow(index),
                    icon: const Icon(Icons.access_time_rounded),
                    label: Text(l10n.doctorPrescriptionAddTimeButton),
                  ),
                ),
              ],
            ),
            if (hasScheduleError) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                l10n.doctorPrescriptionErrorScheduleRequired,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.error,
                ),
              ),
            ],
          ] else ...[
            TextField(
              key: Key('prescription_freq_note_$index'),
              controller: row.freqNoteController,
              maxLength: kMaxFrequencyNoteLength,
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                labelText: l10n.doctorPrescriptionFreqNoteLabel,
                hintText: l10n.doctorPrescriptionFreqNoteHint,
                errorText: hasScheduleError
                    ? l10n.doctorPrescriptionErrorScheduleRequired
                    : null,
              ),
              onChanged: (_) {
                if (_validationResult != null) {
                  setState(() => _validationResult = null);
                }
              },
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: Key('prescription_instructions_$index'),
            controller: row.instructionsController,
            maxLength: kMaxInstructionsLength,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.doctorPrescriptionInstructionsLabel,
              hintText: l10n.doctorPrescriptionInstructionsHint,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: Key('prescription_duration_$index'),
            controller: row.durationController,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: l10n.doctorPrescriptionDurationLabel,
              hintText: l10n.doctorPrescriptionDurationHint,
              errorText: hasDurationError
                  ? l10n.doctorPrescriptionErrorDurationInvalid
                  : null,
            ),
            onChanged: (_) {
              if (_validationResult != null) {
                setState(() => _validationResult = null);
              }
            },
          ),
          if (errors.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _itemErrorText(errors, l10n),
              key: Key('prescription_item_error_$index'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryView(
    BuildContext context,
    AppLocalizations l10n,
    String locale,
    ThemeData theme,
    AppointmentModel? appt,
  ) {
    final colorScheme = theme.colorScheme;
    final drafts = _buildDrafts();
    final patientName = (appt?.patientName ?? '').trim().isNotEmpty
        ? appt!.patientName!.trim()
        : l10n.doctorPatientNameUnknown;
    final noteText = _doctorNoteController.text.trim();

    return SingleChildScrollView(
      key: const Key('prescription_summary_view'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.doctorPrescriptionSummaryForPatient(patientName),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (appt != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  formatAppointmentDate(appt.preferredDate, locale: locale),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < drafts.length; i++) ...[
          _SummaryItemCard(
            index: i,
            draft: drafts[i],
            l10n: l10n,
            locale: locale,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (noteText.isNotEmpty) ...[
          AppCard(
            key: const Key('prescription_summary_note_card'),
            title: l10n.prescriptionDoctorNoteTitle,
            icon: Icons.notes_rounded,
            child: Text(
              noteText,
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  key: const Key('prescription_summary_edit_button'),
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() => _showSummary = false),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l10n.doctorPrescriptionEditButton),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: SizedBox(
                height: 56,
                child: FilledButton.icon(
                  key: const Key('prescription_summary_send_button'),
                  onPressed: _isSubmitting
                      ? null
                      : () => _sendPrescription(l10n),
                  icon: _isSubmitting
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    _isSubmitting
                        ? l10n.doctorPrescriptionSending
                        : l10n.doctorPrescriptionSendButton,
                  ),
                ),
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
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final appt = widget.initialAppointment ??
        ref.watch(appointmentDetailProvider(widget.appointmentId)).value;

    return Scaffold(
      appBar: AppTopBar(
        title: _showSummary
            ? l10n.doctorPrescriptionSummaryTitle
            : l10n.doctorPrescriptionFormTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: _showSummary
                ? _buildSummaryView(context, l10n, locale, theme, appt)
                : _buildFormView(context, l10n, locale, theme),
          ),
        ),
      ),
    );
  }
}

class _SummaryItemCard extends StatelessWidget {
  final int index;
  final PrescriptionItemDraft draft;
  final AppLocalizations l10n;
  final String locale;

  const _SummaryItemCard({
    required this.index,
    required this.draft,
    required this.l10n,
    required this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final scheduleText = draft.useExactTimes
        ? draft.times
            .map((t) => formatStorageTime(t, locale: locale))
            .join(', ')
        : draft.frequencyNote.trim();
    final dose = draft.doseText.trim();
    final instructions = draft.instructions.trim();
    final duration = draft.durationDaysText.trim();

    return AppCard(
      key: Key('prescription_summary_item_$index'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  dose.isNotEmpty
                      ? '${draft.medicineName.trim()} ($dose)'
                      : draft.medicineName.trim(),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (duration.isNotEmpty)
                Text(
                  l10n.prescriptionDurationDays(
                    localizeDigits(duration, locale),
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            scheduleText,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (instructions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              instructions,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
