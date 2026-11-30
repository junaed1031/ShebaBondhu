import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';

class AddReadingScreen extends ConsumerStatefulWidget {
  final String? initialType;
  final EmergencyUrlLauncher? urlLauncher;

  const AddReadingScreen({
    super.key,
    this.initialType,
    this.urlLauncher,
  });

  @override
  ConsumerState<AddReadingScreen> createState() => _AddReadingScreenState();
}

class _AddReadingScreenState extends ConsumerState<AddReadingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _sugarValueController = TextEditingController();
  final _systolicController = TextEditingController();
  final _diastolicController = TextEditingController();
  final _notesController = TextEditingController();

  late String _selectedType; // 'sugar' | 'bp'
  late String _selectedSugarUnit; // 'mg/dL' | 'mmol/L'
  String? _selectedContext; // 'fasting' | 'after_meal' | 'random'
  late DateTime _measuredAt;

  AutovalidateMode _autovalidateMode = AutovalidateMode.disabled;
  String? _measuredAtError;
  bool _isSaving = false;
  SeverityCardResolution? _triageResolution;
  LocationCoordinates? _lastLocation;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialType == 'bp' ? 'bp' : 'sugar';
    _selectedSugarUnit = ref.read(lastSugarUnitProvider);
    _measuredAt = DateTime.now();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _sugarValueController.dispose();
    _systolicController.dispose();
    _diastolicController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _onTypeChanged(String type) {
    if (type == _selectedType) return;
    setState(() {
      _selectedType = type;
      _autovalidateMode = AutovalidateMode.disabled;
    });
  }

  void _onSugarUnitChanged(String unit) {
    if (unit == _selectedSugarUnit) return;
    setState(() {
      _selectedSugarUnit = unit;
    });
    ref.read(lastSugarUnitProvider.notifier).setUnit(unit);
    if (_autovalidateMode != AutovalidateMode.disabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _formKey.currentState?.validate();
        }
      });
    }
  }

  Future<void> _pickDate(AppLocalizations? l10n) async {
    final now = DateTime.now();
    final earliest = DateTime(now.year, now.month, now.day).subtract(
      const Duration(days: readingMaxPastDays),
    );
    final latest = DateTime(now.year, now.month, now.day);
    final initial = _measuredAt.isBefore(earliest)
        ? earliest
        : (_measuredAt.isAfter(now) ? now : _measuredAt);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: earliest,
      lastDate: latest,
    );
    if (picked == null || !mounted) return;

    setState(() {
      _measuredAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _measuredAt.hour,
        _measuredAt.minute,
      );
      _validateMeasuredAtField(l10n);
    });
  }

  Future<void> _pickTime(AppLocalizations? l10n) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_measuredAt),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _measuredAt = DateTime(
        _measuredAt.year,
        _measuredAt.month,
        _measuredAt.day,
        picked.hour,
        picked.minute,
      );
      _validateMeasuredAtField(l10n);
    });
  }

  bool _validateMeasuredAtField(AppLocalizations? l10n) {
    final err = validateMeasuredAt(_measuredAt);
    _measuredAtError =
        err != null ? measuredAtValidationMessage(err, l10n) : null;
    return err == null;
  }

  Future<void> _saveReading() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _autovalidateMode = AutovalidateMode.onUserInteraction;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    final dateValid = _validateMeasuredAtField(l10n);
    setState(() {});

    if (!formValid || !dateValid) {
      return;
    }

    final notesText = _notesController.text.trim();
    final Map<String, dynamic> payload;

    if (_selectedType == 'sugar') {
      final parsedSugar = parseNormalizedDouble(_sugarValueController.text);
      if (parsedSugar == null) return;
      payload = {
        'type': 'sugar',
        'value': parsedSugar,
        'unit': _selectedSugarUnit,
        if (_selectedContext != null) 'context': _selectedContext,
        'measured_at': formatMeasuredAtIso(_measuredAt),
        if (notesText.isNotEmpty) 'notes': notesText,
      };
    } else {
      final systolic = parseNormalizedInt(_systolicController.text);
      final diastolic = parseNormalizedInt(_diastolicController.text);
      if (systolic == null || diastolic == null) return;
      payload = {
        'type': 'bp',
        'systolic': systolic,
        'diastolic': diastolic,
        'measured_at': formatMeasuredAtIso(_measuredAt),
        if (notesText.isNotEmpty) 'notes': notesText,
      };
    }

    final locationService = ref.read(locationPermissionServiceProvider);
    final location = await locationService.resolveLocationForRequest(
      onShowExplanation: () => showLocationExplanationDialog(context),
    );
    if (!mounted) return;

    setState(() {
      _isSaving = true;
    });

    try {
      final fullPayload = <String, dynamic>{
        ...payload,
        if (location != null && location.isValid)
          'location': location.toJson(),
      };

      final created = await ref
          .read(healthSnapshotProvider.notifier)
          .submitReading(fullPayload);
      if (!mounted) return;

      final resolution = mapSeverityToCard(
        severity: created.severity,
        guardianNotified: created.guardianNotified,
        hasGuardians: created.hasGuardians,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n?.readingSaved ?? 'Reading saved'),
          behavior: SnackBarBehavior.floating,
        ),
      );

      if (resolution.kind == SeverityCardKind.none) {
        try {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/home');
          }
        } catch (_) {
          Navigator.of(context).maybePop();
        }
      } else {
        setState(() {
          _triageResolution = resolution;
          _lastLocation = location;
          _autovalidateMode = AutovalidateMode.disabled;
          _sugarValueController.clear();
          _systolicController.clear();
          _diastolicController.clear();
          _notesController.clear();
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _scrollController.hasClients) {
            _scrollController.animateTo(
              0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n?.readingSaveFailed ?? 'Failed to save reading'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    final locale = l10n?.localeName ?? 'bn';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n?.addReadingTitle ?? 'Add Reading',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Form(
            key: _formKey,
            autovalidateMode: _autovalidateMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_triageResolution != null) ...[
                  if (_triageResolution!.kind == SeverityCardKind.red ||
                      _triageResolution!.kind == SeverityCardKind.selfHarm)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: EmergencyCard(
                        resolution: _triageResolution!,
                        location: _lastLocation,
                        resolveLocation: () => ref
                            .read(locationPermissionServiceProvider)
                            .resolveIfAlreadyGranted(),
                        urlLauncher: widget.urlLauncher,
                      ),
                    )
                  else if (_triageResolution!.kind == SeverityCardKind.yellow)
                    const YellowDoctorCard(),
                  const SizedBox(height: 20),
                ],
                // Type segmented control: Sugar | Blood pressure
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    key: const Key('reading_type_segmented'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      minimumSize: const Size(0, 52),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    segments: [
                      ButtonSegment<String>(
                        value: 'sugar',
                        icon: const Icon(Icons.water_drop_outlined),
                        label: Text(l10n?.readingTypeSugar ?? 'Sugar'),
                      ),
                      ButtonSegment<String>(
                        value: 'bp',
                        icon: const Icon(Icons.favorite_outline_rounded),
                        label: Text(l10n?.readingTypeBp ?? 'Blood pressure'),
                      ),
                    ],
                    selected: {_selectedType},
                    onSelectionChanged: (selection) {
                      if (selection.isNotEmpty) {
                        _onTypeChanged(selection.first);
                      }
                    },
                  ),
                ),

                const SizedBox(height: 24),

                if (_selectedType == 'sugar') ...[
                  // Sugar unit selector
                  Text(
                    l10n?.sugarUnitLabel ?? 'Unit',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      key: const Key('sugar_unit_selector'),
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      segments: [
                        ButtonSegment<String>(
                          value: 'mg/dL',
                          label: Text(l10n?.unitMgDl ?? 'mg/dL'),
                        ),
                        ButtonSegment<String>(
                          value: 'mmol/L',
                          label: Text(l10n?.unitMmolL ?? 'mmol/L'),
                        ),
                      ],
                      selected: {_selectedSugarUnit},
                      onSelectionChanged: (selection) {
                        if (selection.isNotEmpty) {
                          _onSugarUnitChanged(selection.first);
                        }
                      },
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Sugar value input
                  Text(
                    l10n?.sugarValueLabel ?? 'Blood Sugar',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('sugar_value_field'),
                    controller: _sugarValueController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.done,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      hintText: _selectedSugarUnit == 'mmol/L'
                          ? (l10n?.sugarValueHintMmolL ?? '1.1 – 33.3')
                          : (l10n?.sugarValueHintMgDl ?? '20 – 600'),
                      suffixText: _selectedSugarUnit,
                      suffixStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 18,
                      ),
                    ),
                    validator: (value) {
                      final err = validateSugarInput(
                        value ?? '',
                        _selectedSugarUnit,
                      );
                      return err != null
                          ? sugarValidationMessage(err, l10n)
                          : null;
                    },
                  ),

                  const SizedBox(height: 20),

                  // Optional sugar context
                  Text(
                    l10n?.sugarContextLabel ?? 'When measured (Optional)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      _buildContextChip(
                        value: 'fasting',
                        label: l10n?.contextFasting ?? 'Fasting',
                      ),
                      _buildContextChip(
                        value: 'after_meal',
                        label: l10n?.contextAfterMeal ?? 'After meal',
                      ),
                      _buildContextChip(
                        value: 'random',
                        label: l10n?.contextRandom ?? 'Random',
                      ),
                    ],
                  ),
                ] else ...[
                  // Blood pressure systolic input
                  Text(
                    l10n?.bpSystolicLabel ?? 'Systolic (Top)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('bp_systolic_field'),
                    controller: _systolicController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      hintText: l10n?.bpSystolicHint ?? '60 – 300',
                      suffixText: l10n?.unitMmHg ?? 'mmHg',
                      suffixStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 18,
                      ),
                    ),
                    onChanged: (_) {
                      if (_autovalidateMode != AutovalidateMode.disabled) {
                        _formKey.currentState?.validate();
                      }
                    },
                    validator: (value) {
                      final err = validateSystolicInput(
                        value ?? '',
                        rawDiastolic: _diastolicController.text,
                      );
                      return err != null
                          ? bpValidationMessage(err, l10n)
                          : null;
                    },
                  ),

                  const SizedBox(height: 20),

                  // Blood pressure diastolic input
                  Text(
                    l10n?.bpDiastolicLabel ?? 'Diastolic (Bottom)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: const Key('bp_diastolic_field'),
                    controller: _diastolicController,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      hintText: l10n?.bpDiastolicHint ?? '30 – 200',
                      suffixText: l10n?.unitMmHg ?? 'mmHg',
                      suffixStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 18,
                      ),
                    ),
                    onChanged: (_) {
                      if (_autovalidateMode != AutovalidateMode.disabled) {
                        _formKey.currentState?.validate();
                      }
                    },
                    validator: (value) {
                      final err = validateDiastolicInput(value ?? '');
                      return err != null
                          ? bpValidationMessage(err, l10n)
                          : null;
                    },
                  ),
                ],

                const SizedBox(height: 22),

                // Date and time pickers
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.readingDateLabel ?? 'Date',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            key: const Key('reading_date_picker'),
                            onTap: () => _pickDate(l10n),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 54),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: _measuredAtError != null
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.outline,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      formatReadingDate(
                                        _measuredAt,
                                        locale: locale,
                                      ),
                                      style:
                                          theme.textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n?.readingTimeLabel ?? 'Time',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            key: const Key('reading_time_picker'),
                            onTap: () => _pickTime(l10n),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 54),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: _measuredAtError != null
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.outline,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.access_time_rounded,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      formatReadingTime(
                                        _measuredAt,
                                        locale: locale,
                                      ),
                                      style:
                                          theme.textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 16,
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
                  ],
                ),

                if (_measuredAtError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _measuredAtError!,
                    key: const Key('measured_at_validation_error'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // Optional notes
                Text(
                  l10n?.readingNotesLabel ?? 'Notes (Optional)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('reading_notes_field'),
                  controller: _notesController,
                  textInputAction: TextInputAction.done,
                  style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16),
                  decoration: InputDecoration(
                    hintText: l10n?.readingNotesHint ?? 'Optional note',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                // Large Save button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    key: const Key('save_reading_button'),
                    onPressed: _isSaving ? null : _saveReading,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            l10n?.saveReading ?? 'Save Reading',
                            style: const TextStyle(
                              fontSize: 18,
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

  Widget _buildContextChip({
    required String value,
    required String label,
  }) {
    final isSelected = _selectedContext == value;
    return ChoiceChip(
      key: Key('sugar_context_$value'),
      label: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _selectedContext = selected ? value : null;
        });
      },
    );
  }
}
