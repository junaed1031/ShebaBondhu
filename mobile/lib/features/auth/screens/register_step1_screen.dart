import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class RegisterStep1Screen extends ConsumerStatefulWidget {
  const RegisterStep1Screen({super.key});

  @override
  ConsumerState<RegisterStep1Screen> createState() =>
      _RegisterStep1ScreenState();
}

class _RegisterStep1ScreenState extends ConsumerState<RegisterStep1Screen> {
  static const double _maxContentWidth = 480;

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

  AppLocalizations _l10n(BuildContext context) {
    return AppLocalizations.of(context) ??
        lookupAppLocalizations(const Locale('bn'));
  }

  Future<void> _pickDateOfBirth() async {
    final l10n = _l10n(context);
    final now = DateTime.now();
    final initialDate =
        _selectedDob ?? DateTime(now.year - 30, now.month, now.day);
    final firstDate = DateTime(1900);
    final lastDate = DateTime(now.year, now.month, now.day - 1);

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isAfter(lastDate) ? lastDate : initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: l10n.dobLabel,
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
        _errorMessage = _l10n(context).dobRequired;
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
    final l10n = _l10n(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = AppColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.registerTitle),
        actions: [
          IconButton(
            tooltip: l10n.signOut,
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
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
                    // Step 1 of 2 Indicator
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(
                          label: l10n.step1Of2,
                          variant: StatusChipVariant.info,
                          icon: Icons.flag_outlined,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      l10n.registerSubtitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _StepProgressBar(
                      currentStep: 1,
                      totalSteps: 2,
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Error Banner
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

                    // Language Choice Cards
                    SectionHeader(
                      title: l10n.languageLabel,
                      icon: Icons.translate_rounded,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _SelectableOptionCard(
                      optionKey: const Key('register_language_bn'),
                      title: l10n.languageBn,
                      description: l10n.languageBnDesc,
                      icon: Icons.translate_rounded,
                      isSelected: _selectedLanguage == 'bn',
                      onTap: () {
                        setState(() {
                          _selectedLanguage = 'bn';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _SelectableOptionCard(
                      optionKey: const Key('register_language_en'),
                      title: l10n.languageEn,
                      description: l10n.languageEnDesc,
                      icon: Icons.language_rounded,
                      isSelected: _selectedLanguage == 'en',
                      onTap: () {
                        setState(() {
                          _selectedLanguage = 'en';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Role Choice Cards
                    SectionHeader(
                      title: l10n.roleLabel,
                      icon: Icons.assignment_ind_outlined,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _SelectableOptionCard(
                      optionKey: const Key('register_role_patient'),
                      title: l10n.rolePatient,
                      description: l10n.rolePatientDesc,
                      icon: Icons.favorite_outline_rounded,
                      isSelected: _selectedRole == 'patient',
                      onTap: () {
                        setState(() {
                          _selectedRole = 'patient';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _SelectableOptionCard(
                      optionKey: const Key('register_role_guardian'),
                      title: l10n.roleGuardian,
                      description: l10n.roleGuardianDesc,
                      icon: Icons.family_restroom_rounded,
                      isSelected: _selectedRole == 'guardian',
                      onTap: () {
                        setState(() {
                          _selectedRole = 'guardian';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _SelectableOptionCard(
                      optionKey: const Key('register_role_doctor'),
                      title: l10n.roleDoctor,
                      description: l10n.roleDoctorDesc,
                      icon: Icons.medical_services_outlined,
                      isSelected: _selectedRole == 'doctor',
                      onTap: () {
                        setState(() {
                          _selectedRole = 'doctor';
                        });
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Grouped Basic Info Form Fields
                    SectionHeader(
                      title: l10n.personalInfo,
                      icon: Icons.person_outline_rounded,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Full Name
                          TextFormField(
                            key: const Key('register_name_field'),
                            controller: _nameController,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.fullNameLabel,
                              hintText: l10n.fullNameHint,
                              prefixIcon:
                                  const Icon(Icons.person_outline_rounded),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return l10n.nameRequired;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Date of Birth
                          TextFormField(
                            key: const Key('register_dob_field'),
                            controller: _dobController,
                            keyboardType: TextInputType.datetime,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: l10n.dobLabel,
                              hintText: l10n.dobHint,
                              prefixIcon:
                                  const Icon(Icons.calendar_today_outlined),
                              suffixIcon: IconButton(
                                tooltip: l10n.selectDobTooltip,
                                icon: const Icon(Icons.event_outlined),
                                onPressed: _pickDateOfBirth,
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return l10n.dobRequired;
                              }
                              try {
                                final parsed = DateTime.parse(value.trim());
                                final today = DateTime.now();
                                final todayDate = DateTime(
                                  today.year,
                                  today.month,
                                  today.day,
                                );
                                if (!parsed.isBefore(todayDate)) {
                                  return l10n.dobMustBeInPast;
                                }
                              } catch (_) {
                                return l10n.dobInvalidFormat;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Gender Selection
                          Text(
                            l10n.genderLabel,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: [
                                ButtonSegment<String>(
                                  value: 'female',
                                  label: Text(
                                    l10n.genderFemale,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: const Icon(Icons.female_rounded),
                                ),
                                ButtonSegment<String>(
                                  value: 'male',
                                  label: Text(
                                    l10n.genderMale,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  icon: const Icon(Icons.male_rounded),
                                ),
                                ButtonSegment<String>(
                                  value: 'other',
                                  label: Text(
                                    l10n.genderOther,
                                    overflow: TextOverflow.ellipsis,
                                  ),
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
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Phone Number (Optional)
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: l10n.phoneLabel,
                              hintText: l10n.phoneHint,
                              prefixIcon: const Icon(Icons.phone_outlined),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    // Continue Action
                    PrimaryButton(
                      buttonKey: const Key('register_submit_button'),
                      label: l10n.continueButton,
                      icon: Icons.arrow_forward_rounded,
                      isLoading: _isLoading,
                      onPressed: _submitRegistration,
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

class _StepProgressBar extends StatelessWidget {
  final int currentStep;
  final int totalSteps;

  const _StepProgressBar({
    required this.currentStep,
    required this.totalSteps,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        for (int index = 0; index < totalSteps; index++) ...[
          if (index > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Container(
              height: AppSpacing.xs + 2,
              decoration: BoxDecoration(
                color: index < currentStep
                    ? colorScheme.primary
                    : colorScheme.surfaceContainerHighest,
                borderRadius: AppRadius.chipBorder,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SelectableOptionCard extends StatelessWidget {
  final Key optionKey;
  final String title;
  final String description;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  const _SelectableOptionCard({
    required this.optionKey,
    required this.title,
    required this.description,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardSurfaceColor = isDark
        ? colorScheme.surfaceContainerLow
        : colorScheme.surfaceContainerLowest;
    final bgColor = isSelected
        ? colorScheme.primaryContainer.withValues(alpha: isDark ? 0.35 : 0.45)
        : cardSurfaceColor;
    final borderColor =
        isSelected ? colorScheme.primary : colorScheme.outlineVariant;

    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: bgColor,
        borderRadius: AppRadius.cardBorder,
        child: InkWell(
          key: optionKey,
          onTap: onTap,
          borderRadius: AppRadius.cardBorder,
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              borderRadius: AppRadius.cardBorder,
              border: Border.all(
                color: borderColor,
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest,
                    borderRadius: AppRadius.buttonBorder,
                  ),
                  child: Icon(
                    icon,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurfaceVariant,
                    size: 24,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: isSelected ? colorScheme.primary : colorScheme.outline,
                  size: 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
