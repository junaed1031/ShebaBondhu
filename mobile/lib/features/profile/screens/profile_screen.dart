import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/theme/theme_mode_provider.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_settings_provider.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/widgets/doctor_status_banner.dart';
import 'package:sheba_bondhu/features/profile/providers/profile_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  bool _isEditing = false;
  bool _isLoading = false;
  bool _isSavingLanguage = false;
  String? _pendingLanguage;
  String? _errorMessage;

  // Common editable controllers
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late String _selectedLanguage;

  // Patient controllers
  late List<String> _conditions;
  late List<String> _allergies;
  final _conditionInputController = TextEditingController();
  final _allergyInputController = TextEditingController();
  String? _bloodGroup;
  late TextEditingController _heightController;
  late TextEditingController _weightController;
  late TextEditingController _emergencyContactController;

  // Guardian controller
  late TextEditingController _whatsappController;

  // Doctor controllers
  String? _selectedSpecialtyId;
  late TextEditingController _specialtyOtherController;
  late TextEditingController _bmdcController;
  String? _selectedCity;
  late TextEditingController _areaController;
  late TextEditingController _chamberController;
  late TextEditingController _feeController;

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
  void initState() {
    super.initState();
    final profile = ref.read(sessionProvider).userProfile;
    _initControllers(profile);
  }

  void _initControllers(UserModel? profile) {
    _nameController = TextEditingController(text: profile?.name ?? '');
    _phoneController = TextEditingController(text: profile?.phone ?? '');
    _selectedLanguage = profile?.language ?? 'bn';

    _conditions = List<String>.from(profile?.conditions ?? []);
    _allergies = List<String>.from(profile?.allergies ?? []);
    _bloodGroup = profile?.bloodGroup;
    _heightController = TextEditingController(
      text: profile?.heightCm != null ? profile!.heightCm.toString() : '',
    );
    _weightController = TextEditingController(
      text: profile?.weightKg != null ? profile!.weightKg.toString() : '',
    );
    _emergencyContactController = TextEditingController(
      text: profile?.emergencyContact ?? '',
    );

    _whatsappController = TextEditingController(
      text: profile?.whatsappNumber ?? '',
    );

    final rawSpecialty = profile?.specialty?.trim();
    _selectedSpecialtyId =
        matchCanonicalSpecialtyId(rawSpecialty, kFallbackSpecialties) ??
            ((rawSpecialty != null && rawSpecialty.isNotEmpty)
                ? rawSpecialty
                : null);
    _specialtyOtherController = TextEditingController(
      text: profile?.specialtyOther ?? '',
    );
    _bmdcController = TextEditingController(
      text: profile?.bmdcNumber ?? '',
    );
    final rawCity = profile?.city?.trim();
    _selectedCity = matchCanonicalCityValue(rawCity, kFallbackBdDivisions) ??
        ((rawCity != null && rawCity.isNotEmpty) ? rawCity : null);
    _areaController = TextEditingController(text: profile?.area ?? '');
    _chamberController = TextEditingController(
      text: profile?.chamberAddress ?? '',
    );
    _feeController = TextEditingController(
      text: profile?.consultationFee ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _conditionInputController.dispose();
    _allergyInputController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _emergencyContactController.dispose();
    _whatsappController.dispose();
    _specialtyOtherController.dispose();
    _bmdcController.dispose();
    _areaController.dispose();
    _chamberController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  String _initialsFor(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  Future<void> _onQuickLanguageChanged(
    String newLanguage,
    String currentLanguage,
  ) async {
    if (_isSavingLanguage || newLanguage == currentLanguage) {
      return;
    }

    setState(() {
      _isSavingLanguage = true;
      _pendingLanguage = newLanguage;
    });

    try {
      await ref
          .read(profileNotifierProvider.notifier)
          .updateProfile({'language': newLanguage});
      _selectedLanguage = newLanguage;
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n?.languageUpdateError ??
                  'Could not update language. Please try again.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSavingLanguage = false;
          _pendingLanguage = null;
        });
      }
    }
  }

  Future<void> _saveProfile(String role) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final Map<String, dynamic> updateData = {};

    // Common fields
    if (_nameController.text.trim().isNotEmpty) {
      updateData['name'] = _nameController.text.trim();
    }
    updateData['language'] = _selectedLanguage;
    if (_phoneController.text.trim().isNotEmpty) {
      updateData['phone'] = _phoneController.text.trim();
    }

    // Role-specific fields
    if (role == 'patient') {
      updateData['conditions'] = _conditions;
      updateData['allergies'] = _allergies;
      if (_bloodGroup != null) {
        updateData['blood_group'] = _bloodGroup;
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
      if (_selectedCity != null && _selectedCity!.trim().isNotEmpty) {
        updateData['city'] = _selectedCity!.trim();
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

    try {
      await ref
          .read(profileNotifierProvider.notifier)
          .updateProfile(updateData);
      if (mounted) {
        setState(() {
          _isEditing = false;
        });
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n?.profileSaved ?? 'Profile updated successfully'),
            behavior: SnackBarBehavior.floating,
          ),
        );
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

  Future<void> _confirmAndSignOut(
    BuildContext context,
    AppLocalizations? l10n,
  ) async {
    final appColors = context.appColors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(l10n?.signOutConfirmTitle ?? 'Sign out?'),
          content: Text(
            l10n?.signOutConfirmMessage ??
                'You will need to sign in again to access your health records.',
          ),
          actions: [
            TextButton(
              key: const Key('profile_logout_cancel_button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n?.cancel ?? 'Cancel'),
            ),
            FilledButton(
              key: const Key('profile_logout_confirm_button'),
              style: FilledButton.styleFrom(
                backgroundColor: appColors.danger,
                foregroundColor: appColors.onDanger,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n?.signOut ?? 'Sign out'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await ref.read(sessionProvider.notifier).signOut();
    }
  }

  Widget _buildRoleBadge(String role, AppLocalizations? l10n) {
    final String roleLabel;
    final IconData roleIcon;
    final StatusChipVariant variant;

    switch (role) {
      case 'doctor':
        roleLabel = l10n?.roleDoctor ?? 'Doctor';
        roleIcon = Icons.medical_services_outlined;
        variant = StatusChipVariant.success;
        break;
      case 'guardian':
        roleLabel = l10n?.roleGuardian ?? 'Guardian';
        roleIcon = Icons.family_restroom_outlined;
        variant = StatusChipVariant.neutral;
        break;
      default:
        roleLabel = l10n?.rolePatient ?? 'Patient';
        roleIcon = Icons.person_outline_rounded;
        variant = StatusChipVariant.info;
    }

    return StatusChip(
      label: roleLabel,
      icon: roleIcon,
      variant: variant,
    );
  }

  Widget _buildVerificationBadge(String status, AppLocalizations? l10n) {
    final StatusChipVariant variant;
    final String label;
    final IconData icon;

    switch (status) {
      case 'approved':
        variant = StatusChipVariant.success;
        label = l10n?.statusApproved ?? 'Approved';
        icon = Icons.verified_rounded;
        break;
      case 'rejected':
        variant = StatusChipVariant.danger;
        label = l10n?.statusRejected ?? 'Rejected';
        icon = Icons.cancel_outlined;
        break;
      default:
        variant = StatusChipVariant.warning;
        label = l10n?.statusPending ?? 'Verification Pending';
        icon = Icons.hourglass_top_rounded;
    }

    return KeyedSubtree(
      key: const Key('profile_verification_badge'),
      child: StatusChip(
        label: label,
        icon: icon,
        variant: variant,
      ),
    );
  }

  Widget _buildSettingsRow(
    String label,
    String? value,
    IconData icon,
    ThemeData theme, {
    AppLocalizations? l10n,
  }) {
    final isProvided = value != null && value.trim().isNotEmpty;
    final displayValue =
        isProvided ? value : (l10n?.noInfoProvided ?? 'Not provided');

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Icon(icon, size: 20, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    displayValue,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight:
                          isProvided ? FontWeight.w600 : FontWeight.normal,
                      color: isProvided
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChipRow(
    String label,
    List<String>? items,
    IconData icon,
    ThemeData theme,
    AppLocalizations? l10n, {
    StatusChipVariant variant = StatusChipVariant.neutral,
  }) {
    final hasItems = items != null && items.isNotEmpty;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Icon(icon, size: 20, color: theme.colorScheme.primary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (hasItems)
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: items
                          .map(
                            (item) => StatusChip(
                              label: item,
                              variant: variant,
                            ),
                          )
                          .toList(),
                    )
                  else
                    Text(
                      l10n?.noInfoProvided ?? 'Not provided',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupedRows(List<Widget> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          rows[i],
          if (i < rows.length - 1) const Divider(height: 1),
        ],
      ],
    );
  }

  Widget _buildViewMode(
    BuildContext context,
    UserModel profile,
    ThemeData theme,
    AppLocalizations? l10n,
  ) {
    final appColors = context.appColors;
    final isDark = theme.brightness == Brightness.dark;
    final themeMode = ref.watch(themeModeProvider);
    final activeLanguage =
        _pendingLanguage ?? (profile.language == 'en' ? 'en' : 'bn');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Role-specific / Health Profile Section
        if (profile.role == 'patient') ...[
          SectionHeader(
            title: l10n?.healthInfo ?? 'Health Information',
            icon: Icons.favorite_outline_rounded,
          ),
          AppCard(
            child: _buildGroupedRows([
              _buildChipRow(
                l10n?.conditionsLabel ?? 'Existing Health Conditions',
                profile.conditions,
                Icons.healing_outlined,
                theme,
                l10n,
              ),
              _buildChipRow(
                l10n?.allergiesLabel ?? 'Known Allergies',
                profile.allergies,
                Icons.warning_amber_rounded,
                theme,
                l10n,
                variant: StatusChipVariant.warning,
              ),
              _buildSettingsRow(
                l10n?.bloodGroupLabel ?? 'Blood Group',
                profile.bloodGroup,
                Icons.bloodtype_outlined,
                theme,
                l10n: l10n,
              ),
              _buildSettingsRow(
                l10n?.heightCmLabel ?? 'Height',
                profile.heightCm != null ? '${profile.heightCm} cm' : null,
                Icons.height_outlined,
                theme,
                l10n: l10n,
              ),
              _buildSettingsRow(
                l10n?.weightKgLabel ?? 'Weight',
                profile.weightKg != null ? '${profile.weightKg} kg' : null,
                Icons.monitor_weight_outlined,
                theme,
                l10n: l10n,
              ),
              _buildSettingsRow(
                l10n?.emergencyContactLabel ?? 'Emergency Contact',
                profile.emergencyContact,
                Icons.contact_phone_outlined,
                theme,
                l10n: l10n,
              ),
            ]),
          ),
        ] else if (profile.role == 'guardian') ...[
          SectionHeader(
            title: l10n?.contactInfo ?? 'Contact Information',
            icon: Icons.contact_phone_outlined,
          ),
          AppCard(
            child: _buildSettingsRow(
              l10n?.whatsappNumberLabel ?? 'WhatsApp Number',
              profile.whatsappNumber,
              Icons.chat_bubble_outline_rounded,
              theme,
              l10n: l10n,
            ),
          ),
        ] else if (profile.role == 'doctor') ...[
          Builder(
            builder: (context) {
              final locale = l10n?.localeName ?? profile.language;
              final specialties =
                  ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
              final divisions =
                  ref.watch(bdDivisionsProvider).value ?? kFallbackBdDivisions;
              final specialtyDisplay = resolveSpecialtyDisplayName(
                specialtyId: profile.specialty,
                specialtyOther: profile.specialtyOther,
                locale: locale,
                catalog: specialties,
              );
              final cityDisplay = displayCityName(
                profile.city,
                divisions,
                locale,
              );
              final feeDisplay = formatConsultationFee(
                profile.consultationFee,
                locale: locale,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: l10n?.professionalInfo ?? 'Professional Information',
                    icon: Icons.medical_services_outlined,
                  ),
                  AppCard(
                    child: _buildGroupedRows([
                      _buildSettingsRow(
                        l10n?.bmdcNumberLabel ?? 'BMDC Registration Number',
                        profile.bmdcNumber,
                        Icons.badge_outlined,
                        theme,
                        l10n: l10n,
                      ),
                      _buildSettingsRow(
                        l10n?.specialtyLabel ?? 'Medical Specialty',
                        specialtyDisplay,
                        Icons.medical_services_outlined,
                        theme,
                        l10n: l10n,
                      ),
                      _buildSettingsRow(
                        l10n?.cityLabel ?? 'City',
                        cityDisplay,
                        Icons.location_city_outlined,
                        theme,
                        l10n: l10n,
                      ),
                      _buildSettingsRow(
                        l10n?.areaLabel ?? 'Area',
                        profile.area,
                        Icons.place_outlined,
                        theme,
                        l10n: l10n,
                      ),
                      _buildSettingsRow(
                        l10n?.chamberAddressLabel ??
                            'Chamber / Hospital Address',
                        profile.chamberAddress,
                        Icons.local_hospital_outlined,
                        theme,
                        l10n: l10n,
                      ),
                      _buildSettingsRow(
                        l10n?.consultationFeeLabel ?? 'Consultation Fee',
                        feeDisplay,
                        Icons.payments_outlined,
                        theme,
                        l10n: l10n,
                      ),
                    ]),
                  ),
                ],
              );
            },
          ),
        ],
        const SizedBox(height: AppSpacing.lg),

        // Language Section
        SectionHeader(
          title: l10n?.languageSection ?? 'Language',
          icon: Icons.language_outlined,
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n?.languageLabel ?? 'Preferred Language',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (_isSavingLanguage)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<String>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                selected: {activeLanguage},
                segments: [
                  ButtonSegment<String>(
                    value: 'bn',
                    label: Text(
                      l10n?.languageBnShort ?? 'বাংলা',
                      key: const Key('profile_lang_bn'),
                    ),
                  ),
                  ButtonSegment<String>(
                    value: 'en',
                    label: Text(
                      l10n?.languageEn ?? 'English',
                      key: const Key('profile_lang_en'),
                    ),
                  ),
                ],
                onSelectionChanged: _isSavingLanguage
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) {
                          _onQuickLanguageChanged(
                            selection.first,
                            activeLanguage,
                          );
                        }
                      },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Appearance Section
        SectionHeader(
          title: l10n?.appearanceSection ?? 'Appearance',
          icon: Icons.palette_outlined,
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n?.themeModeLabel ?? 'Theme',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                ),
                selected: {themeMode},
                segments: [
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.system,
                    label: Text(
                      l10n?.themeModeSystem ?? 'System',
                      key: const Key('profile_theme_system'),
                    ),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.light,
                    label: Text(
                      l10n?.themeModeLight ?? 'Light',
                      key: const Key('profile_theme_light'),
                    ),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark,
                    label: Text(
                      l10n?.themeModeDark ?? 'Dark',
                      key: const Key('profile_theme_dark'),
                    ),
                  ),
                ],
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(selection.first);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Voice Section
        SectionHeader(
          title: l10n?.voiceSection ?? 'Voice',
          icon: Icons.mic_none_rounded,
        ),
        AppCard(
          child: SwitchListTile(
            key: const Key('profile_voice_auto_send_switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              l10n?.voiceAutoSendSettingTitle ??
                  'Send voice messages automatically',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              l10n?.voiceAutoSendSettingSubtitle ??
                  'Wait 3 seconds after speaking, then send automatically. Actions still require your confirmation.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            value: ref.watch(voiceAutoSendProvider),
            onChanged: (value) {
              ref.read(voiceAutoSendProvider.notifier).setEnabled(value);
            },
          ),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Account Section
        SectionHeader(
          title: l10n?.accountSection ?? 'Account',
          icon: Icons.person_outline_rounded,
        ),
        AppCard(
          child: _buildGroupedRows([
            _buildSettingsRow(
              l10n?.fullNameLabel ?? 'Full Name',
              profile.name,
              Icons.person_outline,
              theme,
              l10n: l10n,
            ),
            _buildSettingsRow(
              l10n?.phoneLabel ?? 'Phone Number',
              profile.phone,
              Icons.phone_outlined,
              theme,
              l10n: l10n,
            ),
          ]),
        ),
        const SizedBox(height: AppSpacing.lg),

        // Danger-styled Logout Button
        SizedBox(
          height: 56,
          child: OutlinedButton.icon(
            key: const Key('profile_logout_button'),
            onPressed: () => _confirmAndSignOut(context, l10n),
            icon: const Icon(Icons.logout_rounded),
            label: Text(l10n?.signOut ?? 'Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: appColors.danger,
              side: BorderSide(color: appColors.danger.withValues(alpha: 0.5)),
              backgroundColor: appColors.dangerContainer.withValues(
                alpha: isDark ? 0.2 : 0.45,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.buttonBorder,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditMode(String role, ThemeData theme, AppLocalizations? l10n) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Account Section
          SectionHeader(
            title: l10n?.accountSection ?? 'Account',
            icon: Icons.person_outline_rounded,
          ),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('profile_edit_name_field'),
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: l10n?.fullNameLabel ?? 'Full Name',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return l10n?.nameRequired ?? 'Name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                TextFormField(
                  key: const Key('profile_edit_phone_field'),
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: l10n?.phoneLabel ?? 'Phone Number',
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Language Section
          SectionHeader(
            title: l10n?.languageSection ?? 'Language',
            icon: Icons.language_outlined,
          ),
          AppCard(
            child: DropdownButtonFormField<String>(
              key: const Key('profile_edit_language_dropdown'),
              initialValue: _selectedLanguage,
              decoration: InputDecoration(
                labelText: l10n?.languageLabel ?? 'Preferred Language',
                prefixIcon: const Icon(Icons.language_outlined),
              ),
              items: [
                DropdownMenuItem(
                  value: 'bn',
                  child: Text(l10n?.languageBn ?? 'বাংলা (Bangla)'),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Text(l10n?.languageEn ?? 'English'),
                ),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedLanguage = val;
                  });
                }
              },
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Role-specific fields
          if (role == 'patient') ...[
            SectionHeader(
              title: l10n?.healthInfo ?? 'Health Information',
              icon: Icons.favorite_outline_rounded,
            ),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _conditionInputController,
                          decoration: InputDecoration(
                            labelText: l10n?.addCondition ?? 'Add condition',
                            isDense: true,
                          ),
                          onSubmitted: (val) {
                            if (val.trim().isNotEmpty) {
                              setState(() {
                                _conditions.add(val.trim());
                                _conditionInputController.clear();
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton.filledTonal(
                        tooltip: l10n?.addCondition ?? 'Add condition',
                        icon: const Icon(Icons.add),
                        onPressed: () {
                          if (_conditionInputController.text
                              .trim()
                              .isNotEmpty) {
                            setState(() {
                              _conditions
                                  .add(_conditionInputController.text.trim());
                              _conditionInputController.clear();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  if (_conditions.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: _conditions.map((c) {
                        return Chip(
                          label: Text(c),
                          deleteIcon: const Icon(Icons.close, size: 16),
                          onDeleted: () =>
                              setState(() => _conditions.remove(c)),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _allergyInputController,
                          decoration: InputDecoration(
                            labelText: l10n?.addAllergy ?? 'Add allergy',
                            isDense: true,
                          ),
                          onSubmitted: (val) {
                            if (val.trim().isNotEmpty) {
                              setState(() {
                                _allergies.add(val.trim());
                                _allergyInputController.clear();
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton.filledTonal(
                        tooltip: l10n?.addAllergy ?? 'Add allergy',
                        icon: const Icon(Icons.add),
                        onPressed: () {
                          if (_allergyInputController.text.trim().isNotEmpty) {
                            setState(() {
                              _allergies
                                  .add(_allergyInputController.text.trim());
                              _allergyInputController.clear();
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  if (_allergies.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: _allergies.map((a) {
                        return Chip(
                          label: Text(a),
                          deleteIcon: const Icon(Icons.close, size: 16),
                          onDeleted: () =>
                              setState(() => _allergies.remove(a)),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<String>(
                    key: const Key('profile_edit_blood_group_dropdown'),
                    initialValue: _bloodGroup,
                    decoration: InputDecoration(
                      labelText: l10n?.bloodGroupLabel ?? 'Blood Group',
                      prefixIcon: const Icon(Icons.bloodtype_outlined),
                    ),
                    items: _bloodGroups.map((bg) {
                      return DropdownMenuItem(value: bg, child: Text(bg));
                    }).toList(),
                    onChanged: (val) => setState(() => _bloodGroup = val),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('profile_edit_height_field'),
                          controller: _heightController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: l10n?.heightCmLabel ?? 'Height (cm)',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextFormField(
                          key: const Key('profile_edit_weight_field'),
                          controller: _weightController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: l10n?.weightKgLabel ?? 'Weight (kg)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    key: const Key('profile_edit_emergency_field'),
                    controller: _emergencyContactController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: l10n?.emergencyContactLabel ??
                          'Emergency Contact Phone',
                      prefixIcon: const Icon(Icons.contact_phone_outlined),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (role == 'guardian') ...[
            SectionHeader(
              title: l10n?.contactInfo ?? 'Contact Information',
              icon: Icons.contact_phone_outlined,
            ),
            AppCard(
              child: TextFormField(
                key: const Key('profile_edit_whatsapp_field'),
                controller: _whatsappController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l10n?.whatsappNumberLabel ?? 'WhatsApp Number',
                  prefixIcon: const Icon(Icons.chat_bubble_outline_rounded),
                ),
              ),
            ),
          ] else if (role == 'doctor') ...[
            Builder(
              builder: (context) {
                final locale = l10n?.localeName ?? _selectedLanguage;
                final specialties =
                    ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;
                final divisions =
                    ref.watch(bdDivisionsProvider).value ?? kFallbackBdDivisions;
                final cities = flattenBdCities(divisions);

                final hasSelectedSpecialtyInCatalog =
                    _selectedSpecialtyId != null &&
                        specialties.any((s) => s.id == _selectedSpecialtyId);
                final hasSelectedCityInCatalog = _selectedCity != null &&
                    cities.any((c) => c.value == _selectedCity);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      title: l10n?.professionalInfo ?? 'Professional Information',
                      icon: Icons.medical_services_outlined,
                    ),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            key: const Key('profile_edit_bmdc_field'),
                            controller: _bmdcController,
                            decoration: InputDecoration(
                              labelText: l10n?.bmdcNumberLabel ??
                                  'BMDC Registration Number',
                              prefixIcon: const Icon(Icons.badge_outlined),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return l10n?.bmdcRequired ??
                                    'BMDC number is required';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          DropdownButtonFormField<String>(
                            key: const Key('profile_edit_specialty_dropdown'),
                            initialValue: _selectedSpecialtyId,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText:
                                  l10n?.specialtyLabel ?? 'Medical Specialty',
                              hintText: l10n?.specialtySelectHint ??
                                  'Select medical specialty',
                              prefixIcon: const Icon(
                                Icons.medical_services_outlined,
                              ),
                            ),
                            items: [
                              if (_selectedSpecialtyId != null &&
                                  !hasSelectedSpecialtyInCatalog)
                                DropdownMenuItem<String>(
                                  value: _selectedSpecialtyId,
                                  child: Text(
                                    _selectedSpecialtyId!,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ...specialties.map(
                                (item) => DropdownMenuItem<String>(
                                  value: item.id,
                                  child: Text(
                                    item.displayName(locale),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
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
                                return l10n?.specialtyRequired ??
                                    'Specialty is required';
                              }
                              return null;
                            },
                          ),
                          if (_selectedSpecialtyId == 'other') ...[
                            const SizedBox(height: AppSpacing.lg),
                            TextFormField(
                              key: const Key('profile_edit_specialty_other_field'),
                              controller: _specialtyOtherController,
                              maxLength: 100,
                              decoration: InputDecoration(
                                labelText: l10n?.specialtyOtherLabel ??
                                    'Other Specialty',
                                hintText: l10n?.specialtyOtherHint ??
                                    'Enter your specialty',
                                prefixIcon: const Icon(Icons.edit_note_rounded),
                              ),
                              validator: (val) {
                                if (_selectedSpecialtyId == 'other') {
                                  final trimmed = val?.trim() ?? '';
                                  if (trimmed.isEmpty) {
                                    return l10n?.specialtyOtherRequired ??
                                        'Please specify your specialty';
                                  }
                                  if (trimmed.length > 100) {
                                    return l10n?.specialtyOtherTooLong ??
                                        'Specialty must be at most 100 characters';
                                  }
                                }
                                return null;
                              },
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          DropdownButtonFormField<String?>(
                            key: const Key('profile_edit_city_dropdown'),
                            initialValue: _selectedCity,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: l10n?.cityLabel ?? 'City',
                              hintText: l10n?.citySelectHint ?? 'Select city',
                              prefixIcon: const Icon(
                                Icons.location_city_outlined,
                              ),
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  l10n?.citySelectHint ?? 'Select city',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_selectedCity != null &&
                                  !hasSelectedCityInCatalog)
                                DropdownMenuItem<String?>(
                                  value: _selectedCity,
                                  child: Text(
                                    _selectedCity!,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ...cities.map((city) {
                                final cityLabel = city.displayName(locale);
                                final divLabel =
                                    city.divisionDisplayName(locale);
                                final fullLabel = cityLabel == divLabel
                                    ? cityLabel
                                    : '$cityLabel ($divLabel)';
                                return DropdownMenuItem<String?>(
                                  value: city.value,
                                  child: Text(
                                    fullLabel,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                              }),
                            ],
                            onChanged: (value) {
                              setState(() {
                                _selectedCity = value;
                              });
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            key: const Key('profile_edit_area_field'),
                            controller: _areaController,
                            decoration: InputDecoration(
                              labelText: l10n?.areaLabel ?? 'Area',
                              prefixIcon: const Icon(Icons.place_outlined),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            key: const Key('profile_edit_chamber_field'),
                            controller: _chamberController,
                            decoration: InputDecoration(
                              labelText: l10n?.chamberAddressLabel ??
                                  'Chamber / Hospital Address',
                              prefixIcon:
                                  const Icon(Icons.local_hospital_outlined),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            key: const Key('profile_edit_fee_field'),
                            controller: _feeController,
                            decoration: InputDecoration(
                              labelText: l10n?.consultationFeeLabel ??
                                  'Consultation Fee',
                              prefixIcon: const Icon(Icons.payments_outlined),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ],

          const SizedBox(height: AppSpacing.xl),

          // Save / Cancel buttons
          PrimaryButton(
            buttonKey: const Key('profile_save_button'),
            label: l10n?.saveChanges ?? 'Save Changes',
            isLoading: _isLoading,
            onPressed: () => _saveProfile(role),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: OutlinedButton(
              key: const Key('profile_cancel_button'),
              onPressed: _isLoading
                  ? null
                  : () {
                      setState(() {
                        _isEditing = false;
                        _initControllers(
                            ref.read(sessionProvider).userProfile);
                      });
                    },
              child: Text(l10n?.cancel ?? 'Cancel'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final appColors = context.appColors;
    final session = ref.watch(sessionProvider);
    final profile = session.userProfile;
    final role = profile?.role ?? 'patient';

    return Scaffold(
      appBar: AppTopBar(
        title: l10n?.profileTitle ?? 'My Profile',
        showProfileButton: false,
        actions: [
          if (!_isEditing)
            IconButton(
              key: const Key('profile_edit_button'),
              tooltip: l10n?.editProfile ?? 'Edit Profile',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                setState(() {
                  _isEditing = true;
                });
              },
            ),
        ],
      ),
      body: SafeArea(
        child: profile == null
            ? const LoadingView()
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.lg,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Profile Header Card
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor:
                                    theme.colorScheme.primaryContainer,
                                child: Text(
                                  _initialsFor(profile.name),
                                  style:
                                      theme.textTheme.headlineMedium?.copyWith(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.lg),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile.name,
                                      style:
                                          theme.textTheme.titleLarge?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (profile.email != null &&
                                        profile.email!.trim().isNotEmpty) ...[
                                      const SizedBox(height: AppSpacing.xs),
                                      Text(
                                        profile.email!,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: AppSpacing.sm),
                                    Wrap(
                                      spacing: AppSpacing.sm,
                                      runSpacing: AppSpacing.xs,
                                      children: [
                                        _buildRoleBadge(role, l10n),
                                        if (role == 'doctor' &&
                                            profile.verificationStatus != null)
                                          _buildVerificationBadge(
                                            profile.verificationStatus!,
                                            l10n,
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),

                        if (role == 'doctor') ...[
                          DoctorStatusBanner(
                            verificationStatus: profile.verificationStatus,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],

                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: appColors.dangerContainer,
                              borderRadius: AppRadius.chipBorder,
                            ),
                            child: Text(
                              _errorMessage!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: appColors.onDangerContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                        ],

                        if (_isEditing)
                          _buildEditMode(role, theme, l10n)
                        else
                          _buildViewMode(context, profile, theme, l10n),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
