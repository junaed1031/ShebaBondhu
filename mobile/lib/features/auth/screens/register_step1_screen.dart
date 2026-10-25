import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';

class RegisterStep1Screen extends ConsumerStatefulWidget {
  const RegisterStep1Screen({super.key});

  @override
  ConsumerState<RegisterStep1Screen> createState() => _RegisterStep1ScreenState();
}

class _RegisterStep1ScreenState extends ConsumerState<RegisterStep1Screen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _dobController = TextEditingController();
  final _phoneController = TextEditingController();

  DateTime? _selectedDob;
  String _selectedGender = 'female';
  String _selectedRole = 'patient';
  String _selectedLanguage = 'bn';
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _dobController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final initialDate = _selectedDob ?? DateTime(now.year - 30, now.month, now.day);
    final firstDate = DateTime(1900);
    final lastDate = DateTime(now.year, now.month, now.day - 1);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: AppLocalizations.of(context)?.dobLabel ?? 'Date of Birth',
    );

    if (picked != null) {
      setState(() {
        _selectedDob = picked;
        _dobController.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _submitRegistration() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_dobController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = AppLocalizations.of(context)?.dobRequired ??
            'Date of birth is required';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final request = RegisterRequest(
      name: _nameController.text.trim(),
      dateOfBirth: _dobController.text.trim(),
      gender: _selectedGender,
      role: _selectedRole,
      language: _selectedLanguage,
      phone: _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : null,
    );

    try {
      await ref.read(sessionProvider.notifier).register(request);
      // Navigation is handled automatically by GoRouter auth guard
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.registerTitle ?? 'Create your account'),
        actions: [
          IconButton(
            tooltip: l10n?.signOut ?? 'Sign out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n?.registerSubtitle ?? 'Step 1 of 2: Basic Information',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              color: theme.colorScheme.error,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onErrorContainer,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Full Name
                    TextFormField(
                      key: const Key('register_name_field'),
                      controller: _nameController,
                      decoration: InputDecoration(
                        labelText: l10n?.fullNameLabel ?? 'Full Name',
                        hintText: l10n?.fullNameHint ?? 'Enter your full name',
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return l10n?.nameRequired ?? 'Name is required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Date of Birth
                    TextFormField(
                      key: const Key('register_dob_field'),
                      controller: _dobController,
                      keyboardType: TextInputType.datetime,
                      decoration: InputDecoration(
                        labelText: l10n?.dobLabel ?? 'Date of Birth',
                        hintText: l10n?.dobHint ?? 'YYYY-MM-DD',
                        prefixIcon: const Icon(Icons.calendar_today_outlined),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.event_outlined),
                          onPressed: _pickDateOfBirth,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return l10n?.dobRequired ??
                              'Date of birth is required';
                        }
                        try {
                          final parsed = DateTime.parse(value.trim());
                          final today = DateTime.now();
                          final todayDate =
                              DateTime(today.year, today.month, today.day);
                          if (!parsed.isBefore(todayDate)) {
                            return l10n?.dobMustBeInPast ??
                                'Date of birth must be in the past';
                          }
                        } catch (_) {
                          return 'Invalid date format (YYYY-MM-DD)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Gender Selection
                    Text(
                      l10n?.genderLabel ?? 'Gender',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment<String>(
                          value: 'female',
                          label: Text(l10n?.genderFemale ?? 'Female'),
                          icon: const Icon(Icons.female_rounded),
                        ),
                        ButtonSegment<String>(
                          value: 'male',
                          label: Text(l10n?.genderMale ?? 'Male'),
                          icon: const Icon(Icons.male_rounded),
                        ),
                        ButtonSegment<String>(
                          value: 'other',
                          label: Text(l10n?.genderOther ?? 'Other'),
                          icon: const Icon(Icons.transgender_rounded),
                        ),
                      ],
                      selected: {_selectedGender},
                      onSelectionChanged: (Set<String> newSelection) {
                        setState(() {
                          _selectedGender = newSelection.first;
                        });
                      },
                    ),
                    const SizedBox(height: 20),

                    // Role Selection
                    Text(
                      l10n?.roleLabel ?? 'Select your role',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildRoleCard(
                      key: const Key('register_role_patient'),
                      role: 'patient',
                      title: l10n?.rolePatient ?? 'Patient',
                      description: l10n?.rolePatientDesc ??
                          'I need care and medicine tracking',
                      icon: Icons.person_pin_circle_outlined,
                      isSelected: _selectedRole == 'patient',
                    ),
                    const SizedBox(height: 8),
                    _buildRoleCard(
                      key: const Key('register_role_guardian'),
                      role: 'guardian',
                      title: l10n?.roleGuardian ?? 'Guardian',
                      description: l10n?.roleGuardianDesc ??
                          'I care for an elderly family member',
                      icon: Icons.family_restroom_rounded,
                      isSelected: _selectedRole == 'guardian',
                    ),
                    const SizedBox(height: 8),
                    _buildRoleCard(
                      key: const Key('register_role_doctor'),
                      role: 'doctor',
                      title: l10n?.roleDoctor ?? 'Doctor',
                      description: l10n?.roleDoctorDesc ??
                          'I am a registered medical practitioner',
                      icon: Icons.medical_services_outlined,
                      isSelected: _selectedRole == 'doctor',
                    ),
                    const SizedBox(height: 20),

                    // Language Selection
                    Text(
                      l10n?.languageLabel ?? 'Preferred Language',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment<String>(
                          value: 'bn',
                          label: Text(l10n?.languageBn ?? 'বাংলা'),
                        ),
                        ButtonSegment<String>(
                          value: 'en',
                          label: Text(l10n?.languageEn ?? 'English'),
                        ),
                      ],
                      selected: {_selectedLanguage},
                      onSelectionChanged: (Set<String> newSelection) {
                        setState(() {
                          _selectedLanguage = newSelection.first;
                        });
                      },
                    ),
                    const SizedBox(height: 20),

                    // Phone Number (Optional)
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: l10n?.phoneLabel ?? 'Phone Number (Optional)',
                        hintText: l10n?.phoneHint ?? '+88017XXXXXXXX',
                        prefixIcon: const Icon(Icons.phone_outlined),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Submit Button
                    FilledButton(
                      key: const Key('register_submit_button'),
                      onPressed: _isLoading ? null : _submitRegistration,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              l10n?.continueButton ?? 'Continue',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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

  Widget _buildRoleCard({
    required Key key,
    required String role,
    required String title,
    required String description,
    required IconData icon,
    required bool isSelected,
  }) {
    final theme = Theme.of(context);
    final borderColor = isSelected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;
    final bgColor = isSelected
        ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
        : theme.colorScheme.surface;

    return InkWell(
      key: key,
      onTap: () {
        setState(() {
          _selectedRole = role;
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
              size: 28,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }
}
