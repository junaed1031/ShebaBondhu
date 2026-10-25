import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/profile/providers/profile_provider.dart';

class RegisterStep2Screen extends ConsumerStatefulWidget {
  const RegisterStep2Screen({super.key});

  @override
  ConsumerState<RegisterStep2Screen> createState() => _RegisterStep2ScreenState();
}

class _RegisterStep2ScreenState extends ConsumerState<RegisterStep2Screen> {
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
  final _specialtyController = TextEditingController();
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
    _specialtyController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _chamberController.dispose();
    _feeController.dispose();
    super.dispose();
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
        updateData['emergency_contact'] = _emergencyContactController.text.trim();
      }
    } else if (role == 'guardian') {
      if (_whatsappController.text.trim().isNotEmpty) {
        updateData['whatsapp_number'] = _whatsappController.text.trim();
      }
    } else if (role == 'doctor') {
      if (_specialtyController.text.trim().isNotEmpty) {
        updateData['specialty'] = _specialtyController.text.trim();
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


  Widget _buildPatientForm(ThemeData theme, AppLocalizations? l10n) {
    final commonConditions = [
      {'name': l10n?.conditionDiabetes ?? 'Diabetes', 'key': 'Diabetes'},
      {
        'name': l10n?.conditionHypertension ?? 'Hypertension',
        'key': 'Hypertension'
      },
      {'name': l10n?.conditionHeartDisease ?? 'Heart Disease', 'key': 'Heart Disease'},
      {
        'name': l10n?.conditionKidneyDisease ?? 'Kidney Disease',
        'key': 'Kidney Disease'
      },
      {'name': l10n?.conditionAsthma ?? 'Asthma', 'key': 'Asthma'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Health Conditions
        Text(
          l10n?.conditionsLabel ?? 'Existing Health Conditions',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: commonConditions.map((cond) {
            final isSelected = _selectedConditions.contains(cond['key']);
            return FilterChip(
              key: Key('condition_chip_${cond['key']}'),
              label: Text(cond['name']!),
              selected: isSelected,
              onSelected: (selected) {
                if (selected) {
                  _addCondition(cond['key']!);
                } else {
                  _removeCondition(cond['key']!);
                }
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('step2_custom_condition_input'),
                controller: _conditionInputController,
                decoration: InputDecoration(
                  hintText: l10n?.conditionsHint ?? 'Other condition...',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: _addCondition,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const Key('step2_add_condition_button'),
              icon: const Icon(Icons.add),
              tooltip: l10n?.addCondition ?? 'Add condition',
              onPressed: () => _addCondition(_conditionInputController.text),
            ),
          ],
        ),
        if (_selectedConditions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _selectedConditions.map((cond) {
              return Chip(
                label: Text(cond),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => _removeCondition(cond),
              );
            }).toList(),
          ),
        ],

        const Divider(height: 32),

        // Allergies
        Text(
          l10n?.allergiesLabel ?? 'Known Allergies',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('step2_allergy_input'),
                controller: _allergyInputController,
                decoration: InputDecoration(
                  hintText: l10n?.allergiesHint ?? 'e.g. Penicillin, Dust',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: _addAllergy,
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              key: const Key('step2_add_allergy_button'),
              icon: const Icon(Icons.add),
              tooltip: l10n?.addAllergy ?? 'Add allergy',
              onPressed: () => _addAllergy(_allergyInputController.text),
            ),
          ],
        ),
        if (_selectedAllergies.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _selectedAllergies.map((allergy) {
              return Chip(
                label: Text(allergy),
                deleteIcon: const Icon(Icons.close, size: 16),
                onDeleted: () => _removeAllergy(allergy),
              );
            }).toList(),
          ),
        ],

        const Divider(height: 32),

        // Blood Group
        DropdownButtonFormField<String>(
          key: const Key('step2_blood_group_dropdown'),
          initialValue: _selectedBloodGroup,
          decoration: InputDecoration(
            labelText: l10n?.bloodGroupLabel ?? 'Blood Group',
            hintText: l10n?.bloodGroupHint ?? 'Select blood group',
            prefixIcon: const Icon(Icons.bloodtype_outlined),
            border: const OutlineInputBorder(),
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
        const SizedBox(height: 16),

        // Height & Weight
        Row(
          children: [
            Expanded(
              child: TextFormField(
                key: const Key('step2_height_field'),
                controller: _heightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n?.heightCmLabel ?? 'Height (cm)',
                  hintText: l10n?.heightCmHint ?? 'e.g. 165',
                  prefixIcon: const Icon(Icons.height_outlined),
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val != null && val.trim().isNotEmpty) {
                    final h = double.tryParse(val.trim());
                    if (h == null || h <= 0 || h > 300) {
                      return '1-300';
                    }
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: TextFormField(
                key: const Key('step2_weight_field'),
                controller: _weightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n?.weightKgLabel ?? 'Weight (kg)',
                  hintText: l10n?.weightKgHint ?? 'e.g. 68',
                  prefixIcon: const Icon(Icons.monitor_weight_outlined),
                  border: const OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val != null && val.trim().isNotEmpty) {
                    final w = double.tryParse(val.trim());
                    if (w == null || w <= 0 || w > 500) {
                      return '1-500';
                    }
                  }
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Emergency Contact
        TextFormField(
          key: const Key('step2_emergency_contact_field'),
          controller: _emergencyContactController,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: l10n?.emergencyContactLabel ?? 'Emergency Contact Phone',
            hintText: l10n?.emergencyContactHint ?? '+8801XXXXXXXXX',
            prefixIcon: const Icon(Icons.contact_phone_outlined),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildGuardianForm(ThemeData theme, AppLocalizations? l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          key: const Key('step2_whatsapp_field'),
          controller: _whatsappController,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: l10n?.whatsappNumberLabel ?? 'WhatsApp Number',
            hintText: l10n?.whatsappNumberHint ?? '+8801XXXXXXXXX',
            prefixIcon: const Icon(Icons.chat_bubble_outline_rounded),
            border: const OutlineInputBorder(),
            helperText: l10n?.whatsappNumberDesc ??
                'Emergency alerts and health updates will be shared via this number.',
            helperMaxLines: 2,
          ),
        ),
      ],
    );
  }

  Widget _buildDoctorForm(ThemeData theme, AppLocalizations? l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Notice banner
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: theme.colorScheme.secondary.withValues(alpha: 0.2),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: theme.colorScheme.secondary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n?.doctorVerificationNote ??
                      'Your profile will be reviewed by administrators before appearing in doctor searches.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // BMDC Number (required)
        TextFormField(
          key: const Key('step2_bmdc_field'),
          controller: _bmdcController,
          decoration: InputDecoration(
            labelText: l10n?.bmdcNumberLabel ?? 'BMDC Registration Number',
            hintText: l10n?.bmdcNumberHint ?? 'e.g. A-12345',
            prefixIcon: const Icon(Icons.badge_outlined),
            border: const OutlineInputBorder(),
          ),
          validator: (val) {
            if (val == null || val.trim().isEmpty) {
              return l10n?.bmdcRequired ?? 'BMDC number is required';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),

        // Medical Specialty (required)
        TextFormField(
          key: const Key('step2_specialty_field'),
          controller: _specialtyController,
          decoration: InputDecoration(
            labelText: l10n?.specialtyLabel ?? 'Medical Specialty',
            hintText: l10n?.specialtyHint ?? 'e.g. Medicine, Cardiology',
            prefixIcon: const Icon(Icons.medical_services_outlined),
            border: const OutlineInputBorder(),
          ),
          validator: (val) {
            if (val == null || val.trim().isEmpty) {
              return l10n?.specialtyRequired ?? 'Specialty is required';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),

        // City & Area
        Row(
          children: [
            Expanded(
              child: TextFormField(
                key: const Key('step2_city_field'),
                controller: _cityController,
                decoration: InputDecoration(
                  labelText: l10n?.cityLabel ?? 'City',
                  hintText: l10n?.cityHint ?? 'e.g. Dhaka',
                  prefixIcon: const Icon(Icons.location_city_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                key: const Key('step2_area_field'),
                controller: _areaController,
                decoration: InputDecoration(
                  labelText: l10n?.areaLabel ?? 'Area',
                  hintText: l10n?.areaHint ?? 'e.g. Dhanmondi',
                  prefixIcon: const Icon(Icons.place_outlined),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Chamber Address
        TextFormField(
          key: const Key('step2_chamber_field'),
          controller: _chamberController,
          decoration: InputDecoration(
            labelText: l10n?.chamberAddressLabel ?? 'Chamber / Hospital Address',
            hintText: l10n?.chamberAddressHint ?? 'e.g. Lab Aid Hospital',
            prefixIcon: const Icon(Icons.local_hospital_outlined),
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),

        // Consultation Fee
        TextFormField(
          key: const Key('step2_fee_field'),
          controller: _feeController,
          decoration: InputDecoration(
            labelText: l10n?.consultationFeeLabel ?? 'Consultation Fee',
            hintText: l10n?.consultationFeeHint ?? 'e.g. 800 BDT',
            prefixIcon: const Icon(Icons.payments_outlined),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final role = session.userProfile?.role ?? 'patient';

    String subtitle;
    if (role == 'guardian') {
      subtitle = l10n?.registerStep2SubtitleGuardian ??
          'Step 2 of 2: Guardian Details';
    } else if (role == 'doctor') {
      subtitle = l10n?.registerStep2SubtitleDoctor ??
          'Step 2 of 2: Doctor Information';
    } else {
      subtitle = l10n?.registerStep2SubtitlePatient ??
          'Step 2 of 2: Health Profile (Optional)';
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.registerStep2Title ?? 'Complete Your Profile'),
        actions: [
          TextButton(
            key: const Key('step2_skip_button'),
            onPressed: _isLoading ? null : _skipForNow,
            child: Text(
              l10n?.skipForNow ?? 'Skip for now',
              style: TextStyle(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n?.registerStep2Title ?? 'Complete Your Profile',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.colorScheme.error.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: theme.colorScheme.onErrorContainer),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (role == 'patient')
                      _buildPatientForm(theme, l10n)
                    else if (role == 'guardian')
                      _buildGuardianForm(theme, l10n)
                    else if (role == 'doctor')
                      _buildDoctorForm(theme, l10n),

                    const SizedBox(height: 32),

                    // Submit button
                    FilledButton(
                      key: const Key('step2_save_button'),
                      onPressed: _isLoading ? null : () => _submitForm(role),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(l10n?.saveAndContinue ?? 'Save & Continue'),
                    ),
                    const SizedBox(height: 12),

                    // Skip button
                    OutlinedButton(
                      key: const Key('step2_skip_button_bottom'),
                      onPressed: _isLoading ? null : _skipForNow,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(l10n?.skipForNow ?? 'Skip for now'),
                    ),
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
