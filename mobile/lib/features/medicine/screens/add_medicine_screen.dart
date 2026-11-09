import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';

class AddMedicineScreen extends ConsumerStatefulWidget {
  final MedicineModel? medicineToEdit;

  const AddMedicineScreen({
    super.key,
    this.medicineToEdit,
  });

  @override
  ConsumerState<AddMedicineScreen> createState() => _AddMedicineScreenState();
}

class _AddMedicineScreenState extends ConsumerState<AddMedicineScreen> {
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

    _nameController = TextEditingController(text: edit?.name ?? '');
    _doseController = TextEditingController(text: edit?.dose ?? '');
    _instructionsController =
        TextEditingController(text: edit?.instructions ?? '');

    _selectedFrequency = edit?.frequency ?? 'once';
    _selectedTimes = edit?.times != null && edit!.times.isNotEmpty
        ? List<String>.from(edit.times)
        : ['08:00'];

    if (edit?.startDate != null) {
      _startDate = parseDateString(edit!.startDate) ?? DateTime.now();
    } else {
      _startDate = DateTime.now();
    }

    _endDate = parseDateString(edit?.endDate);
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
        ? parseTimeString(_selectedTimes[editIndex])
        : TimeOfDay.now();

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (picked != null) {
      final timeStr = formatTimeOfDayTo24Hour(picked);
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
    setState(() {
      _selectedTimes.removeAt(index);
      if (_selectedTimes.isEmpty) {
        _timeValidationError =
            AppLocalizations.of(context)?.reminderTimesRequired ??
                'At least one reminder time is required';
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
      _dateValidationError =
          AppLocalizations.of(context)?.endDateBeforeStartDate ??
              'End date must be after start date';
      return false;
    }
    _dateValidationError = null;
    return true;
  }

  Future<void> _saveMedicine() async {
    final l10n = AppLocalizations.of(context);

    // Validate form
    final formValid = _formKey.currentState?.validate() ?? false;

    // Validate times
    if (_selectedTimes.isEmpty) {
      setState(() {
        _timeValidationError = l10n?.reminderTimesRequired ??
            'At least one reminder time is required';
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

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.medicineSaved ?? 'Medicine saved successfully',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${l10n?.medicineSaveFailed ?? "Failed to save medicine"}: $e',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    final title = _isEditing
        ? (l10n?.editMedicineTitle ?? 'Edit Medicine')
        : (l10n?.addMedicineTitle ?? 'Add Medicine');

    final buttonLabel = _isEditing
        ? (l10n?.saveChanges ?? 'Save Changes')
        : (l10n?.saveMedicine ?? 'Save Medicine');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Medicine Name
                Text(
                  l10n?.medicineNameLabel ?? 'Medicine Name',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('medicine_name_field'),
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                  decoration: InputDecoration(
                    hintText: l10n?.medicineNameHint ?? 'e.g. Metformin, Napa',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.medication_outlined),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n?.medicineNameRequired ??
                          'Medicine name is required';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // 2. Dose
                Text(
                  l10n?.doseLabel ?? 'Dose',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('medicine_dose_field'),
                  controller: _doseController,
                  textInputAction: TextInputAction.next,
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                  decoration: InputDecoration(
                    hintText: l10n?.doseHint ?? 'e.g. 500mg, 1 tablet',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.straighten_rounded),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n?.doseRequired ?? 'Dose is required';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // 3. Frequency
                Text(
                  l10n?.frequencyLabel ?? 'Frequency',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const Key('medicine_frequency_field'),
                  initialValue: _selectedFrequency,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontSize: 16,
                    color: theme.colorScheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.repeat_rounded),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'once',
                      child: Text(l10n?.freqOnce ?? 'Once daily'),
                    ),
                    DropdownMenuItem(
                      value: 'twice',
                      child: Text(l10n?.freqTwice ?? 'Twice daily'),
                    ),
                    DropdownMenuItem(
                      value: 'thrice',
                      child: Text(l10n?.freqThrice ?? 'Three times daily'),
                    ),
                    DropdownMenuItem(
                      value: 'custom',
                      child: Text(l10n?.freqCustom ?? 'Custom'),
                    ),
                  ],
                  onChanged: _onFrequencyChanged,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l10n?.frequencyRequired ??
                          'Please select frequency';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // 4. Reminder Times
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n?.reminderTimesLabel ?? 'Reminder Times',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      key: const Key('add_time_button'),
                      onPressed: () => _pickTime(),
                      icon: const Icon(Icons.add_alarm_rounded, size: 18),
                      label: Text(l10n?.addReminderTime ?? 'Add Time'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (int i = 0; i < _selectedTimes.length; i++)
                      InputChip(
                        key: Key('time_chip_$i'),
                        avatar: const Icon(Icons.access_time_rounded, size: 18),
                        label: Text(
                          formatTimeStringToDisplay(
                              context, _selectedTimes[i]),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => _pickTime(editIndex: i),
                        onDeleted: () => _removeTime(i),
                        deleteIcon: const Icon(Icons.close_rounded, size: 18),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                  ],
                ),

                if (_timeValidationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _timeValidationError!,
                    key: const Key('time_validation_error'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // 5. Optional Instructions
                Text(
                  l10n?.instructionsLabel ?? 'Instructions (Optional)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('medicine_instructions_field'),
                  controller: _instructionsController,
                  textInputAction: TextInputAction.done,
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                  decoration: InputDecoration(
                    hintText:
                        l10n?.instructionsHint ?? 'e.g. After meal, Before meal',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    prefixIcon: const Icon(Icons.info_outline_rounded),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                // Helper instruction suggestion chips
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: Text(l10n?.instructionAfterMeal ?? 'After meal'),
                      onPressed: () {
                        setState(() {
                          _instructionsController.text =
                              l10n?.instructionAfterMeal ?? 'After meal';
                        });
                      },
                    ),
                    ActionChip(
                      label: Text(l10n?.instructionBeforeMeal ?? 'Before meal'),
                      onPressed: () {
                        setState(() {
                          _instructionsController.text =
                              l10n?.instructionBeforeMeal ?? 'Before meal';
                        });
                      },
                    ),
                    ActionChip(
                      label: Text(l10n?.instructionWithFood ?? 'With food'),
                      onPressed: () {
                        setState(() {
                          _instructionsController.text =
                              l10n?.instructionWithFood ?? 'With food';
                        });
                      },
                    ),
                    ActionChip(
                      label: Text(l10n?.instructionAtBedtime ?? 'At bedtime'),
                      onPressed: () {
                        setState(() {
                          _instructionsController.text =
                              l10n?.instructionAtBedtime ?? 'At bedtime';
                        });
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // 6. Dates
                Row(
                  children: [
                    // Start Date
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.startDateLabel ?? 'Start Date',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            key: const Key('medicine_start_date_field'),
                            onTap: _pickStartDate,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outline,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      formatDateToString(_startDate),
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    // End Date
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.endDateLabel ?? 'End Date (Optional)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            key: const Key('medicine_end_date_field'),
                            onTap: _pickEndDate,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: theme.colorScheme.outline,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.event_available_rounded,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _endDate != null
                                          ? formatDateToString(_endDate!)
                                          : (l10n?.selectDate ?? 'Select date'),
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: _endDate != null
                                            ? theme.colorScheme.onSurface
                                            : theme.colorScheme.onSurfaceVariant,
                                        fontWeight: _endDate != null
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                      ),
                                    ),
                                  ),
                                  if (_endDate != null)
                                    GestureDetector(
                                      key: const Key('clear_end_date_button'),
                                      onTap: () {
                                        setState(() {
                                          _endDate = null;
                                          _dateValidationError = null;
                                        });
                                      },
                                      child: const Icon(
                                        Icons.clear_rounded,
                                        size: 18,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                if (_dateValidationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _dateValidationError!,
                    key: const Key('date_validation_error'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                const SizedBox(height: 36),

                // Save button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton(
                    key: const Key('medicine_save_button'),
                    onPressed: _isSaving ? null : _saveMedicine,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            buttonLabel,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
