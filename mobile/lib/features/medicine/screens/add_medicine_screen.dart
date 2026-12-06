import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';

class AddMedicineRouteArgs {
  final MedicineModel? medicineToEdit;
  final MedicineFormPrefill? prefill;
  final VoidCallback? onSaved;

  const AddMedicineRouteArgs({
    this.medicineToEdit,
    this.prefill,
    this.onSaved,
  });
}

class AddMedicineScreen extends ConsumerStatefulWidget {
  final MedicineModel? medicineToEdit;
  final MedicineFormPrefill? prefill;
  final VoidCallback? onSaved;

  const AddMedicineScreen({
    super.key,
    this.medicineToEdit,
    this.prefill,
    this.onSaved,
  });

  @override
  ConsumerState<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends ConsumerState<AddMedicineScreen> {
  static const double _maxContentWidth = 520;

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _doseController;
  late final TextEditingController _instructionsController;

  String? _selectedFrequency;
  late List<String> _selectedTimes; // HH:mm 24-hr format
  late DateTime _startDate;
  DateTime? _endDate;

  bool _isSaving = false;
  String? _timeValidationError;
  String? _dateValidationError;

  bool get _isEditing => widget.medicineToEdit != null;

  @override
  void initState() {
    super.initState();
    final edit = widget.medicineToEdit;
    final prefill = widget.prefill;

    _nameController =
        TextEditingController(text: edit?.name ?? prefill?.name ?? '');
    _doseController =
        TextEditingController(text: edit?.dose ?? prefill?.dose ?? '');
    _instructionsController = TextEditingController(
      text: edit?.instructions ?? prefill?.instructions ?? '',
    );

    if (edit != null) {
      _selectedFrequency = edit.frequency;
      _selectedTimes = edit.times.isNotEmpty
          ? List<String>.from(edit.times)
          : ['08:00'];
      _startDate = parseDateString(edit.startDate) ?? DateTime.now();
      _endDate = parseDateString(edit.endDate);
    } else if (prefill != null) {
      _selectedTimes = prefill.times.isNotEmpty
          ? List<String>.from(prefill.times)
          : ['08:00'];
      _selectedFrequency = prefill.frequency ??
          (_selectedTimes.length == 1
              ? 'once'
              : (_selectedTimes.length == 2
                  ? 'twice'
                  : (_selectedTimes.length == 3 ? 'thrice' : 'custom')));
      _startDate = parseDateString(prefill.startDate) ?? DateTime.now();
      _endDate = parseDateString(prefill.endDate);
    } else {
      _selectedFrequency = 'once';
      _selectedTimes = ['08:00'];
      _startDate = DateTime.now();
      _endDate = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _doseController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  void _onFrequencyChanged(String? freq) {
    if (freq == null) return;
    setState(() {
      _selectedFrequency = freq;
      // Provide helpful default reminder times if not already modified or if switching
      if (!_isEditing) {
        switch (freq) {
          case 'once':
            _selectedTimes = ['08:00'];
            break;
          case 'twice':
            _selectedTimes = ['08:00', '20:00'];
            break;
          case 'thrice':
            _selectedTimes = ['08:00', '14:00', '20:00'];
            break;
          case 'custom':
            if (_selectedTimes.isEmpty) {
              _selectedTimes = ['08:00'];
            }
            break;
        }
        _timeValidationError = null;
      }
    });
  }

  Future<void> _pickTime({int? editIndex}) async {
    final initial = editIndex != null && editIndex < _selectedTimes.length
        ? storageStringToTimeOfDay(_selectedTimes[editIndex])
        : TimeOfDay.now();

    final picked = await showAppTimePicker(
      context: context,
      initialTime: initial,
    );

    if (picked != null) {
      final timeStr = timeOfDayToStorageString(picked);
      setState(() {
        if (editIndex != null && editIndex < _selectedTimes.length) {
          _selectedTimes[editIndex] = timeStr;
        } else {
          if (!_selectedTimes.contains(timeStr)) {
            _selectedTimes.add(timeStr);
          }
        }
        _selectedTimes.sort();
        _timeValidationError = null;
      });
    }
  }

  void _removeTime(int index) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    setState(() {
      _selectedTimes.removeAt(index);
      if (_selectedTimes.isEmpty) {
        _timeValidationError = l10n.reminderTimesRequired;
      }
    });
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _startDate = picked;
        _validateDates();
      });
    }
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _startDate.add(const Duration(days: 7)),
      firstDate: _startDate,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _endDate = picked;
        _validateDates();
      });
    }
  }

  bool _validateDates() {
    if (_endDate != null && _endDate!.isBefore(_startDate)) {
      final l10n = AppLocalizations.of(context) ??
          lookupAppLocalizations(const Locale('bn'));
      _dateValidationError = l10n.endDateBeforeStartDate;
      return false;
    }
    _dateValidationError = null;
    return true;
  }

  Future<void> _saveMedicine() async {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);

    // Validate form
    final formValid = _formKey.currentState?.validate() ?? false;

    // Validate times
    if (_selectedTimes.isEmpty) {
      setState(() {
        _timeValidationError = l10n.reminderTimesRequired;
      });
    } else {
      setState(() {
        _timeValidationError = null;
      });
    }

    // Validate dates
    final datesValid = _validateDates();

    if (!formValid || _selectedTimes.isEmpty || !datesValid) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    final payload = {
      'name': _nameController.text.trim(),
      'dose': _doseController.text.trim(),
      'frequency': _selectedFrequency ?? 'once',
      'times': _selectedTimes,
      'instructions': _instructionsController.text.trim().isNotEmpty
          ? _instructionsController.text.trim()
          : null,
      'start_date': formatDateToString(_startDate),
      if (_endDate != null) 'end_date': formatDateToString(_endDate!),
    };

    try {
      final notifier = ref.read(medicineListProvider.notifier);
      if (_isEditing) {
        await notifier.updateMedicine(widget.medicineToEdit!.id, payload);
      } else {
        await notifier.addMedicine(payload);
      }

      widget.onSaved?.call();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.medicineSaved),
          ),
        );
        final router = GoRouter.maybeOf(context);
        if (router != null && router.canPop()) {
          router.pop(true);
        } else {
          Navigator.of(context).maybePop(true);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${l10n.medicineSaveFailed}: $e',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: appColors.onDanger,
              ),
            ),
            backgroundColor: appColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  Widget _buildInlineError(
    BuildContext context, {
    required Key errorKey,
    required String message,
  }) {
    final theme = Theme.of(context);
    final appColors = AppColors.of(context);
    final errorStyle = theme.inputDecorationTheme.errorStyle ??
        theme.textTheme.labelMedium?.copyWith(
          color: appColors.danger,
          fontWeight: FontWeight.w700,
        );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: appColors.danger,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(
              message,
              key: errorKey,
              style: errorStyle,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDatePickerField({
    required BuildContext context,
    required Key fieldKey,
    required String label,
    required String displayText,
    required IconData icon,
    required bool isPlaceholder,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fillColor = theme.inputDecorationTheme.fillColor ??
        colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.45 : 0.5,
        );
    final borderColor = _dateValidationError != null
        ? appColors.danger
        : colorScheme.outline.withValues(alpha: 0.6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        Material(
          color: fillColor,
          borderRadius: AppRadius.buttonBorder,
          child: InkWell(
            key: fieldKey,
            onTap: onTap,
            borderRadius: AppRadius.buttonBorder,
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.md,
              ),
              decoration: BoxDecoration(
                borderRadius: AppRadius.buttonBorder,
                border: Border.all(
                  color: borderColor,
                  width: _dateValidationError != null ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      displayText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isPlaceholder
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onSurface,
                        fontWeight:
                            isPlaceholder ? FontWeight.w400 : FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    trailing,
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = l10n.localeName;

    final title = _isEditing ? l10n.editMedicineTitle : l10n.addMedicineTitle;
    final buttonLabel = _isEditing ? l10n.saveChanges : l10n.saveMedicine;

    final frequencyOptions = <(String, String)>[
      ('once', l10n.freqOnce),
      ('twice', l10n.freqTwice),
      ('thrice', l10n.freqThrice),
      ('custom', l10n.freqCustom),
    ];

    final instructionSuggestions = <String>[
      l10n.instructionAfterMeal,
      l10n.instructionBeforeMeal,
      l10n.instructionWithFood,
      l10n.instructionAtBedtime,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _maxContentWidth,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Section 1: Medicine Details
                          SectionHeader(
                            title: l10n.medicineBasicInfoSection,
                            icon: Icons.medication_outlined,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.medicineNameLabel,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextFormField(
                                  key: const Key('medicine_name_field'),
                                  controller: _nameController,
                                  textInputAction: TextInputAction.next,
                                  style: theme.textTheme.bodyLarge,
                                  decoration: InputDecoration(
                                    hintText: l10n.medicineNameHint,
                                    prefixIcon: const Icon(
                                      Icons.medication_outlined,
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return l10n.medicineNameRequired;
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                Text(
                                  l10n.doseLabel,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextFormField(
                                  key: const Key('medicine_dose_field'),
                                  controller: _doseController,
                                  textInputAction: TextInputAction.next,
                                  style: theme.textTheme.bodyLarge,
                                  decoration: InputDecoration(
                                    hintText: l10n.doseHint,
                                    prefixIcon: const Icon(
                                      Icons.straighten_rounded,
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return l10n.doseRequired;
                                    }
                                    return null;
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: AppSpacing.xl),

                          // Section 2: Schedule & Reminders
                          SectionHeader(
                            title: l10n.medicineScheduleSection,
                            icon: Icons.schedule_rounded,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.frequencyLabel,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                FormField<String>(
                                  initialValue: _selectedFrequency,
                                  validator: (_) {
                                    if (_selectedFrequency == null ||
                                        _selectedFrequency!.isEmpty) {
                                      return l10n.frequencyRequired;
                                    }
                                    return null;
                                  },
                                  builder: (fieldState) {
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          key: const Key(
                                            'medicine_frequency_field',
                                          ),
                                          spacing: AppSpacing.sm,
                                          runSpacing: AppSpacing.sm,
                                          children: frequencyOptions.map((opt) {
                                            final value = opt.$1;
                                            final label = opt.$2;
                                            final isSelected =
                                                _selectedFrequency == value;
                                            return ChoiceChip(
                                              label: Text(label),
                                              selected: isSelected,
                                              showCheckmark: true,
                                              materialTapTargetSize:
                                                  MaterialTapTargetSize.padded,
                                              onSelected: (selected) {
                                                if (selected) {
                                                  _onFrequencyChanged(value);
                                                  fieldState.didChange(value);
                                                }
                                              },
                                            );
                                          }).toList(),
                                        ),
                                        if (fieldState.hasError &&
                                            fieldState.errorText != null)
                                          _buildInlineError(
                                            context,
                                            errorKey: const Key(
                                              'frequency_validation_error',
                                            ),
                                            message: fieldState.errorText!,
                                          ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                const Divider(),
                                const SizedBox(height: AppSpacing.lg),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        l10n.reminderTimesLabel,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    FilledButton.tonalIcon(
                                      key: const Key('add_time_button'),
                                      onPressed: () => _pickTime(),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.lg,
                                          vertical: AppSpacing.sm,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.add_alarm_rounded,
                                        size: 20,
                                      ),
                                      label: Text(l10n.addReminderTime),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  children: [
                                    for (int i = 0;
                                        i < _selectedTimes.length;
                                        i++)
                                      InputChip(
                                        key: Key('time_chip_$i'),
                                        avatar: Icon(
                                          Icons.access_time_rounded,
                                          size: 18,
                                          color: colorScheme.primary,
                                        ),
                                        label: Text(
                                          formatStorageTime(
                                            _selectedTimes[i],
                                            locale: locale,
                                          ),
                                          style: theme.textTheme.labelLarge
                                              ?.copyWith(
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        onPressed: () =>
                                            _pickTime(editIndex: i),
                                        onDeleted: () => _removeTime(i),
                                        deleteIcon: const Icon(
                                          Icons.close_rounded,
                                          size: 18,
                                        ),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.padded,
                                        backgroundColor: colorScheme
                                            .primaryContainer
                                            .withValues(
                                          alpha: isDark ? 0.3 : 0.4,
                                        ),
                                        side: BorderSide(
                                          color: _timeValidationError != null
                                              ? appColors.danger
                                              : colorScheme.primary.withValues(
                                                  alpha: 0.35,
                                                ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (_timeValidationError != null)
                                  _buildInlineError(
                                    context,
                                    errorKey:
                                        const Key('time_validation_error'),
                                    message: _timeValidationError!,
                                  ),
                              ],
                            ),
                          ),

                          const SizedBox(height: AppSpacing.xl),

                          // Section 3: Instructions & Duration
                          SectionHeader(
                            title: l10n.medicineInstructionsDurationSection,
                            icon: Icons.event_note_outlined,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.instructionsLabel,
                                  style: theme.textTheme.titleSmall,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                TextFormField(
                                  key: const Key('medicine_instructions_field'),
                                  controller: _instructionsController,
                                  onChanged: (_) => setState(() {}),
                                  textInputAction: TextInputAction.done,
                                  style: theme.textTheme.bodyLarge,
                                  decoration: InputDecoration(
                                    hintText: l10n.instructionsHint,
                                    prefixIcon: const Icon(
                                      Icons.info_outline_rounded,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.sm,
                                  children: instructionSuggestions.map((label) {
                                    final isSelected =
                                        _instructionsController.text.trim() ==
                                            label;
                                    return ChoiceChip(
                                      label: Text(label),
                                      selected: isSelected,
                                      showCheckmark: true,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.padded,
                                      onSelected: (_) {
                                        setState(() {
                                          _instructionsController.text = label;
                                        });
                                      },
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                const Divider(),
                                const SizedBox(height: AppSpacing.lg),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final textScale = MediaQuery.textScalerOf(
                                      context,
                                    ).scale(1.0);
                                    final useSideBySide =
                                        constraints.maxWidth >= 340 &&
                                            textScale <= 1.2;

                                    final startField = _buildDatePickerField(
                                      context: context,
                                      fieldKey: const Key(
                                        'medicine_start_date_field',
                                      ),
                                      label: l10n.startDateLabel,
                                      displayText: localizeDigits(
                                        formatDateToString(_startDate),
                                        locale,
                                      ),
                                      icon: Icons.calendar_today_rounded,
                                      isPlaceholder: false,
                                      onTap: _pickStartDate,
                                    );

                                    final endField = _buildDatePickerField(
                                      context: context,
                                      fieldKey: const Key(
                                        'medicine_end_date_field',
                                      ),
                                      label: l10n.endDateLabel,
                                      displayText: _endDate != null
                                          ? localizeDigits(
                                              formatDateToString(_endDate!),
                                              locale,
                                            )
                                          : l10n.selectDate,
                                      icon: Icons.event_available_rounded,
                                      isPlaceholder: _endDate == null,
                                      onTap: _pickEndDate,
                                      trailing: _endDate != null
                                          ? IconButton(
                                              key: const Key(
                                                'clear_end_date_button',
                                              ),
                                              tooltip: l10n.clearDate,
                                              constraints: const BoxConstraints(
                                                minWidth: 48,
                                                minHeight: 48,
                                              ),
                                              padding: EdgeInsets.zero,
                                              icon: Icon(
                                                Icons.clear_rounded,
                                                size: 20,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _endDate = null;
                                                  _dateValidationError = null;
                                                });
                                              },
                                            )
                                          : null,
                                    );

                                    if (useSideBySide) {
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(child: startField),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(child: endField),
                                        ],
                                      );
                                    }

                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        startField,
                                        const SizedBox(height: AppSpacing.md),
                                        endField,
                                      ],
                                    );
                                  },
                                ),
                                if (_dateValidationError != null)
                                  _buildInlineError(
                                    context,
                                    errorKey:
                                        const Key('date_validation_error'),
                                    message: _dateValidationError!,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Sticky Bottom PrimaryButton
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: _maxContentWidth,
                  ),
                  child: PrimaryButton(
                    buttonKey: const Key('medicine_save_button'),
                    label: buttonLabel,
                    icon: _isEditing
                        ? Icons.check_rounded
                        : Icons.save_outlined,
                    isLoading: _isSaving,
                    onPressed: _saveMedicine,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
