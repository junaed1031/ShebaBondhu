import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/profile/providers/profile_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class RegisterStep2Screen extends ConsumerStatefulWidget {
  const RegisterStep2Screen({super.key});

  @override
  ConsumerState<RegisterStep2Screen> createState() =>
      _RegisterStep2ScreenState();
}

class _RegisterStep2ScreenState extends ConsumerState<RegisterStep2Screen> {
  static const double _maxContentWidth = 480;

  final _formKey = GlobalKey<FormState>();

  // Patient fields
  final List<String> _selectedConditions = [];
  final List<String> _selectedAllergies = [];
  final _conditionInputController = TextEditingController();
  final _allergyInputController = TextEditingController();
  String? _selectedBloodGroup;
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _emergencyContactController = TextEditingController();

  // Guardian fields
  final _whatsappController = TextEditingController();

  // Doctor fields
  final _bmdcController = TextEditingController();
  String? _selectedSpecialtyId;
  final _specialtyOtherController = TextEditingController();
  final _cityController = TextEditingController();
  final _areaController = TextEditingController();
  final _chamberController = TextEditingController();
  final _feeController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;

  final List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

  @override
  void dispose() {
    _conditionInputController.dispose();
    _allergyInputController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _emergencyContactController.dispose();
    _whatsappController.dispose();
    _bmdcController.dispose();
    _specialtyOtherController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _chamberController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  AppLocalizations _l10n(BuildContext context) {
    return AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
  }

  void _addCondition(String condition) {
    final trimmed = condition.trim();
    if (trimmed.isNotEmpty && !_selectedConditions.contains(trimmed)) {
      setState(() {
        _selectedConditions.add(trimmed);
        _conditionInputController.clear();
      });
    }
  }

  void _removeCondition(String condition) {
    setState(() {
      _selectedConditions.remove(condition);
    });
  }

  void _addAllergy(String allergy) {
    final trimmed = allergy.trim();
    if (trimmed.isNotEmpty && !_selectedAllergies.contains(trimmed)) {
      setState(() {
        _selectedAllergies.add(trimmed);
        _allergyInputController.clear();
      });
    }
  }

  void _removeAllergy(String allergy) {
    setState(() {
      _selectedAllergies.remove(allergy);
    });
  }

  Future<void> _submitForm(String role) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final Map<String, dynamic> updateData = {};

    if (role == 'patient') {
      if (_selectedConditions.isNotEmpty) {
        updateData['conditions'] = _selectedConditions;
      }
      if (_selectedAllergies.isNotEmpty) {
        updateData['allergies'] = _selectedAllergies;
      }
      if (_selectedBloodGroup != null) {
        updateData['blood_group'] = _selectedBloodGroup;
      }
      if (_heightController.text.trim().isNotEmpty) {
        final h = double.tryParse(_heightController.text.trim());
        if (h != null) updateData['height_cm'] = h;
      }
      if (_weightController.text.trim().isNotEmpty) {
        final w = double.tryParse(_weightController.text.trim());
        if (w != null) updateData['weight_kg'] = w;
      }
      if (_emergencyContactController.text.trim().isNotEmpty) {
        updateData['emergency_contact'] =
            _emergencyContactController.text.trim();
      }
    } else if (role == 'guardian') {
      if (_whatsappController.text.trim().isNotEmpty) {
        updateData['whatsapp_number'] = _whatsappController.text.trim();
      }
    } else if (role == 'doctor') {
      if (_selectedSpecialtyId != null &&
          _selectedSpecialtyId!.trim().isNotEmpty) {
        updateData['specialty'] = _selectedSpecialtyId!.trim();
        if (_selectedSpecialtyId == 'other') {
          updateData['specialty_other'] =
              _specialtyOtherController.text.trim();
        }
      }
      if (_bmdcController.text.trim().isNotEmpty) {
        updateData['bmdc_number'] = _bmdcController.text.trim();
      }
      if (_cityController.text.trim().isNotEmpty) {
        updateData['city'] = _cityController.text.trim();
      }
      if (_areaController.text.trim().isNotEmpty) {
        updateData['area'] = _areaController.text.trim();
      }
      if (_chamberController.text.trim().isNotEmpty) {
        updateData['chamber_address'] = _chamberController.text.trim();
      }
      if (_feeController.text.trim().isNotEmpty) {
        updateData['consultation_fee'] = _feeController.text.trim();
      }
    }

    if (updateData.isEmpty) {
      // Nothing was filled in, proceed to home
      if (mounted) {
        try {
          context.go('/home');
        } catch (_) {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        }
      }
      return;
    }

    try {
      await ref.read(profileNotifierProvider.notifier).updateProfile(updateData);
      if (mounted) {
        try {
          context.go('/home');
        } catch (_) {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _skipForNow() {
    try {
      context.go('/home');
    } catch (_) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    }
  }

  Widget _buildPatientForm(ThemeData theme, AppLocalizations l10n) {
    final commonConditions = [
      {'name': l10n.conditionDiabetes, 'key': 'Diabetes'},
      {'name': l10n.conditionHypertension, 'key': 'Hypertension'},
      {'name': l10n.conditionHeartDisease, 'key': 'Heart Disease'},
      {'name': l10n.conditionKidneyDisease, 'key': 'Kidney Disease'},
      {'name': l10n.conditionAsthma, 'key': 'Asthma'},
    ];
    final presetKeys = commonConditions.map((c) => c['key']!).toSet();
    final customConditions =
        _selectedConditions.where((c) => !presetKeys.contains(c)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Health Conditions Section
        SectionHeader(
          title: l10n.conditionsLabel,
          icon: Icons.monitor_heart_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  ...commonConditions.map((cond) {
                    final key = cond['key']!;
                    final isSelected = _selectedConditions.contains(key);
                    return FilterChip(
                      key: Key('condition_chip_$key'),
                      label: Text(cond['name']!),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) {
                          _addCondition(key);
                        } else {
                          _removeCondition(key);
                        }
                      },
                    );
                  }),
                  ...customConditions.map((customCond) {
                    return FilterChip(
                      label: Text(customCond),
                      selected: true,
                      onSelected: (_) => _removeCondition(customCond),
                    );
                  }),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('step2_custom_condition_input'),
                      controller: _conditionInputController,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: l10n.conditionsHint,
                      ),
                      onSubmitted: _addCondition,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filledTonal(
                    key: const Key('step2_add_condition_button'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    tooltip: l10n.addCondition,
                    onPressed: () =>
                        _addCondition(_conditionInputController.text),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        // 2. Allergies Section
        SectionHeader(
          title: l10n.allergiesLabel,
          icon: Icons.warning_amber_rounded,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('step2_allergy_input'),
                      controller: _allergyInputController,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: l10n.allergiesHint,
                      ),
                      onSubmitted: _addAllergy,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton.filledTonal(
                    key: const Key('step2_add_allergy_button'),
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    tooltip: l10n.addAllergy,
                    onPressed: () => _addAllergy(_allergyInputController.text),
                  ),
                ],
              ),
              if (_selectedAllergies.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: _selectedAllergies.map((allergy) {
                    return InputChip(
                      label: Text(allergy),
                      deleteIcon: const Icon(Icons.close_rounded, size: 18),
                      onDeleted: () => _removeAllergy(allergy),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        // 3. Body Info Section
        SectionHeader(
          title: l10n.bodyInfoSectionTitle,
          icon: Icons.accessibility_new_rounded,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                key: const Key('step2_blood_group_dropdown'),
                initialValue: _selectedBloodGroup,
                decoration: InputDecoration(
                  labelText: l10n.bloodGroupLabel,
                  hintText: l10n.bloodGroupHint,
                  prefixIcon: const Icon(Icons.bloodtype_outlined),
                ),
                items: _bloodGroups.map((bg) {
                  return DropdownMenuItem(
                    value: bg,
                    child: Text(bg),
                  );
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedBloodGroup = val;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final heightField = TextFormField(
                    key: const Key('step2_height_field'),
                    controller: _heightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.heightCmLabel,
                      hintText: l10n.heightCmHint,
                      prefixIcon: const Icon(Icons.height_outlined),
                    ),
                    validator: (val) {
                      if (val != null && val.trim().isNotEmpty) {
                        final h = double.tryParse(val.trim());
                        if (h == null || h <= 0 || h > 300) {
                          return l10n.heightRangeError;
                        }
                      }
                      return null;
                    },
                  );
                  final weightField = TextFormField(
                    key: const Key('step2_weight_field'),
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.weightKgLabel,
                      hintText: l10n.weightKgHint,
                      prefixIcon: const Icon(Icons.monitor_weight_outlined),
                    ),
                    validator: (val) {
                      if (val != null && val.trim().isNotEmpty) {
                        final w = double.tryParse(val.trim());
                        if (w == null || w <= 0 || w > 500) {
                          return l10n.weightRangeError;
                        }
                      }
                      return null;
                    },
                  );

                  if (constraints.maxWidth >= 300) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: heightField),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: weightField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      heightField,
                      const SizedBox(height: AppSpacing.lg),
                      weightField,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        // 4. Emergency Contact Section
        SectionHeader(
          title: l10n.emergencyContactSectionTitle,
          icon: Icons.contact_phone_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: TextFormField(
            key: const Key('step2_emergency_contact_field'),
            controller: _emergencyContactController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.emergencyContactLabel,
              hintText: l10n.emergencyContactHint,
              prefixIcon: const Icon(Icons.contact_phone_outlined),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGuardianForm(ThemeData theme, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: l10n.contactInfo,
          icon: Icons.chat_bubble_outline_rounded,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: TextFormField(
            key: const Key('step2_whatsapp_field'),
            controller: _whatsappController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.whatsappNumberLabel,
              hintText: l10n.whatsappNumberHint,
              prefixIcon: const Icon(Icons.chat_bubble_outline_rounded),
              helperText: l10n.whatsappNumberDesc,
              helperMaxLines: 2,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDoctorForm(ThemeData theme, AppLocalizations l10n) {
    final appColors = AppColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Verification notice banner
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: appColors.infoContainer,
            borderRadius: AppRadius.buttonBorder,
            border: Border.all(
              color: appColors.info.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: appColors.info,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.doctorVerificationNote,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: appColors.onInfoContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),

        SectionHeader(
          title: l10n.professionalInfo,
          icon: Icons.medical_services_outlined,
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // BMDC Number (required)
              TextFormField(
                key: const Key('step2_bmdc_field'),
                controller: _bmdcController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.bmdcNumberLabel,
                  hintText: l10n.bmdcNumberHint,
                  prefixIcon: const Icon(Icons.badge_outlined),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return l10n.bmdcRequired;
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Medical Specialty (required)
              Builder(
                builder: (context) {
                  final specialties = ref.watch(specialtiesProvider).value ??
                      kFallbackSpecialties;
                  final locale = l10n.localeName;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<String>(
                        key: const Key('step2_specialty_field'),
                        initialValue: _selectedSpecialtyId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: l10n.specialtyLabel,
                          hintText: l10n.specialtySelectHint,
                          prefixIcon:
                              const Icon(Icons.medical_services_outlined),
                        ),
                        items: specialties
                            .map(
                              (item) => DropdownMenuItem<String>(
                                value: item.id,
                                child: Text(
                                  item.displayName(locale),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          setState(() {
                            _selectedSpecialtyId = value;
                            if (value != 'other') {
                              _specialtyOtherController.clear();
                            }
                          });
                        },
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return l10n.specialtyRequired;
                          }
                          return null;
                        },
                      ),
                      if (_selectedSpecialtyId == 'other') ...[
                        const SizedBox(height: AppSpacing.lg),
                        TextFormField(
                          key: const Key('step2_specialty_other_field'),
                          controller: _specialtyOtherController,
                          maxLength: 100,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: l10n.specialtyOtherLabel,
                            hintText: l10n.specialtyOtherHint,
                            prefixIcon: const Icon(Icons.edit_note_rounded),
                          ),
                          validator: (val) {
                            if (_selectedSpecialtyId == 'other') {
                              final trimmed = val?.trim() ?? '';
                              if (trimmed.isEmpty) {
                                return l10n.specialtyOtherRequired;
                              }
                              if (trimmed.length > 100) {
                                return l10n.specialtyOtherTooLong;
                              }
                            }
                            return null;
                          },
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // City & Area
              LayoutBuilder(
                builder: (context, constraints) {
                  final cityField = TextFormField(
                    key: const Key('step2_city_field'),
                    controller: _cityController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.cityLabel,
                      hintText: l10n.cityHint,
                      prefixIcon: const Icon(Icons.location_city_outlined),
                    ),
                  );
                  final areaField = TextFormField(
                    key: const Key('step2_area_field'),
                    controller: _areaController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: l10n.areaLabel,
                      hintText: l10n.areaHint,
                      prefixIcon: const Icon(Icons.place_outlined),
                    ),
                  );

                  if (constraints.maxWidth >= 300) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: cityField),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: areaField),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      cityField,
                      const SizedBox(height: AppSpacing.lg),
                      areaField,
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Chamber Address
              TextFormField(
                key: const Key('step2_chamber_field'),
                controller: _chamberController,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.chamberAddressLabel,
                  hintText: l10n.chamberAddressHint,
                  prefixIcon: const Icon(Icons.local_hospital_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Consultation Fee
              TextFormField(
                key: const Key('step2_fee_field'),
                controller: _feeController,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: l10n.consultationFeeLabel,
                  hintText: l10n.consultationFeeHint,
                  prefixIcon: const Icon(Icons.payments_outlined),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);
    final session = ref.watch(sessionProvider);
    final role = session.userProfile?.role ?? 'patient';

    final String subtitle;
    if (role == 'guardian') {
      subtitle = l10n.registerStep2SubtitleGuardian;
    } else if (role == 'doctor') {
      subtitle = l10n.registerStep2SubtitleDoctor;
    } else {
      subtitle = l10n.registerStep2SubtitlePatient;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.registerStep2Title),
        actions: [
          TextButton(
            key: const Key('step2_skip_button'),
            onPressed: _isLoading ? null : _skipForNow,
            child: Text(l10n.skipForNow),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Step 2 of 2 Indicator
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(
                          label: l10n.step2Of2,
                          variant: StatusChipVariant.success,
                          icon: Icons.check_circle_outline_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: AppSpacing.xs + 2,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              borderRadius: AppRadius.chipBorder,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Container(
                            height: AppSpacing.xs + 2,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              borderRadius: AppRadius.chipBorder,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      l10n.registerStep2Title,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: appColors.dangerContainer,
                          borderRadius: AppRadius.buttonBorder,
                          border: Border.all(
                            color: appColors.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: appColors.danger,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: appColors.onDangerContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],

                    if (role == 'patient')
                      _buildPatientForm(theme, l10n)
                    else if (role == 'guardian')
                      _buildGuardianForm(theme, l10n)
                    else if (role == 'doctor')
                      _buildDoctorForm(theme, l10n),

                    const SizedBox(height: AppSpacing.xl),

                    // Save Action
                    PrimaryButton(
                      buttonKey: const Key('step2_save_button'),
                      label: l10n.saveAndContinue,
                      icon: Icons.check_rounded,
                      isLoading: _isLoading,
                      onPressed: () => _submitForm(role),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    // Skip Action
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        key: const Key('step2_skip_button_bottom'),
                        onPressed: _isLoading ? null : _skipForNow,
                        child: Text(l10n.skipForNow),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
