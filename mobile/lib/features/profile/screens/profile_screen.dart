import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/auth/data/auth_models.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/profile/providers/profile_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  bool _isEditing = false;
  bool _isLoading = false;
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
  late TextEditingController _specialtyController;
  late TextEditingController _bmdcController;
  late TextEditingController _cityController;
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

    _specialtyController = TextEditingController(
      text: profile?.specialty ?? '',
    );
    _bmdcController = TextEditingController(
      text: profile?.bmdcNumber ?? '',
    );
    _cityController = TextEditingController(text: profile?.city ?? '');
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
    _specialtyController.dispose();
    _bmdcController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _chamberController.dispose();
    _feeController.dispose();
    super.dispose();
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

  Widget _buildRoleBadge(String role, ThemeData theme, AppLocalizations? l10n) {
    String roleLabel;
    IconData roleIcon;
    Color color;

    switch (role) {
      case 'doctor':
        roleLabel = l10n?.roleDoctor ?? 'Doctor';
        roleIcon = Icons.medical_services_outlined;
        color = Colors.teal;
        break;
      case 'guardian':
        roleLabel = l10n?.roleGuardian ?? 'Guardian';
        roleIcon = Icons.family_restroom_outlined;
        color = Colors.indigo;
        break;
      default:
        roleLabel = l10n?.rolePatient ?? 'Patient';
        roleIcon = Icons.person_outline_rounded;
        color = theme.colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(roleIcon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            roleLabel,
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationBadge(
      String status, ThemeData theme, AppLocalizations? l10n) {
    Color color;
    String label;
    IconData icon;

    switch (status) {
      case 'approved':
        color = Colors.green;
        label = l10n?.statusApproved ?? 'Approved';
        icon = Icons.verified_rounded;
        break;
      case 'rejected':
        color = Colors.red;
        label = l10n?.statusRejected ?? 'Rejected';
        icon = Icons.cancel_outlined;
        break;
      default:
        color = Colors.orange;
        label = l10n?.statusPending ?? 'Verification Pending';
        icon = Icons.hourglass_top_rounded;
    }

    return Container(
      key: const Key('profile_verification_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
      String label, String? value, IconData icon, ThemeData theme,
      {AppLocalizations? l10n}) {
    final displayValue = (value != null && value.trim().isNotEmpty)
        ? value
        : (l10n?.noInfoProvided ?? 'Not provided');
    final isProvided = value != null && value.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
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
                const SizedBox(height: 2),
                Text(
                  displayValue,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: isProvided ? FontWeight.w600 : FontWeight.normal,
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
    );
  }

  Widget _buildChipRow(String label, List<String>? items, IconData icon,
      ThemeData theme, AppLocalizations? l10n) {
    final hasItems = items != null && items.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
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
                const SizedBox(height: 6),
                if (hasItems)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: items.map((item) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          item,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      );
                    }).toList(),
                  )
                else
                  Text(
                    l10n?.noInfoProvided ?? 'Not provided',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewMode(
      UserModel profile, ThemeData theme, AppLocalizations? l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Personal Information Card
        Card(
          elevation: 0,
          color: theme.colorScheme.surfaceContainerLow,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n?.personalInfo ?? 'Personal Information',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(height: 20),
                _buildInfoRow(
                  l10n?.fullNameLabel ?? 'Full Name',
                  profile.name,
                  Icons.person_outline,
                  theme,
                  l10n: l10n,
                ),
                _buildInfoRow(
                  l10n?.emailLabel ?? 'Email',
                  profile.email,
                  Icons.email_outlined,
                  theme,
                  l10n: l10n,
                ),
                _buildInfoRow(
                  l10n?.phoneLabel ?? 'Phone Number',
                  profile.phone,
                  Icons.phone_outlined,
                  theme,
                  l10n: l10n,
                ),
                _buildInfoRow(
                  l10n?.languageLabel ?? 'Language',
                  profile.language == 'bn' ? 'বাংলা (Bangla)' : 'English',
                  Icons.language_outlined,
                  theme,
                  l10n: l10n,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Role-Specific Card
        if (profile.role == 'patient') ...[
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n?.healthInfo ?? 'Health Information',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(height: 20),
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
                  ),
                  _buildInfoRow(
                    l10n?.bloodGroupLabel ?? 'Blood Group',
                    profile.bloodGroup,
                    Icons.bloodtype_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.heightCmLabel ?? 'Height',
                    profile.heightCm != null
                        ? '${profile.heightCm} cm'
                        : null,
                    Icons.height_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.weightKgLabel ?? 'Weight',
                    profile.weightKg != null
                        ? '${profile.weightKg} kg'
                        : null,
                    Icons.monitor_weight_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.emergencyContactLabel ?? 'Emergency Contact',
                    profile.emergencyContact,
                    Icons.contact_phone_outlined,
                    theme,
                    l10n: l10n,
                  ),
                ],
              ),
            ),
          ),
        ] else if (profile.role == 'guardian') ...[
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n?.contactInfo ?? 'Contact Information',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(height: 20),
                  _buildInfoRow(
                    l10n?.whatsappNumberLabel ?? 'WhatsApp Number',
                    profile.whatsappNumber,
                    Icons.chat_bubble_outline_rounded,
                    theme,
                    l10n: l10n,
                  ),
                ],
              ),
            ),
          ),
        ] else if (profile.role == 'doctor') ...[
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n?.professionalInfo ?? 'Professional Information',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(height: 20),
                  _buildInfoRow(
                    l10n?.bmdcNumberLabel ?? 'BMDC Registration Number',
                    profile.bmdcNumber,
                    Icons.badge_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.specialtyLabel ?? 'Medical Specialty',
                    profile.specialty,
                    Icons.medical_services_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.cityLabel ?? 'City',
                    profile.city,
                    Icons.location_city_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.areaLabel ?? 'Area',
                    profile.area,
                    Icons.place_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.chamberAddressLabel ?? 'Chamber / Hospital Address',
                    profile.chamberAddress,
                    Icons.local_hospital_outlined,
                    theme,
                    l10n: l10n,
                  ),
                  _buildInfoRow(
                    l10n?.consultationFeeLabel ?? 'Consultation Fee',
                    profile.consultationFee,
                    Icons.payments_outlined,
                    theme,
                    l10n: l10n,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEditMode(String role, ThemeData theme, AppLocalizations? l10n) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Basic fields editable by all roles
          Text(
            l10n?.personalInfo ?? 'Personal Information',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('profile_edit_name_field'),
            controller: _nameController,
            decoration: InputDecoration(
              labelText: l10n?.fullNameLabel ?? 'Full Name',
              prefixIcon: const Icon(Icons.person_outline),
              border: const OutlineInputBorder(),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return l10n?.nameRequired ?? 'Name is required';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('profile_edit_phone_field'),
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: l10n?.phoneLabel ?? 'Phone Number',
              prefixIcon: const Icon(Icons.phone_outlined),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('profile_edit_language_dropdown'),
            initialValue: _selectedLanguage,
            decoration: InputDecoration(
              labelText: l10n?.languageLabel ?? 'Preferred Language',
              prefixIcon: const Icon(Icons.language_outlined),
              border: const OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'bn', child: Text('বাংলা (Bangla)')),
              DropdownMenuItem(value: 'en', child: Text('English')),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedLanguage = val;
                });
              }
            },
          ),
          const Divider(height: 32),

          // Role-specific fields
          if (role == 'patient') ...[
            Text(
              l10n?.healthInfo ?? 'Health Information',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _conditionInputController,
                    decoration: InputDecoration(
                      labelText: l10n?.addCondition ?? 'Add condition',
                      isDense: true,
                      border: const OutlineInputBorder(),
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
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    if (_conditionInputController.text.trim().isNotEmpty) {
                      setState(() {
                        _conditions.add(_conditionInputController.text.trim());
                        _conditionInputController.clear();
                      });
                    }
                  },
                ),
              ],
            ),
            if (_conditions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _conditions.map((c) {
                  return Chip(
                    label: Text(c),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => setState(() => _conditions.remove(c)),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _allergyInputController,
                    decoration: InputDecoration(
                      labelText: l10n?.addAllergy ?? 'Add allergy',
                      isDense: true,
                      border: const OutlineInputBorder(),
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
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  icon: const Icon(Icons.add),
                  onPressed: () {
                    if (_allergyInputController.text.trim().isNotEmpty) {
                      setState(() {
                        _allergies.add(_allergyInputController.text.trim());
                        _allergyInputController.clear();
                      });
                    }
                  },
                ),
              ],
            ),
            if (_allergies.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _allergies.map((a) {
                  return Chip(
                    label: Text(a),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => setState(() => _allergies.remove(a)),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('profile_edit_blood_group_dropdown'),
              initialValue: _bloodGroup,
              decoration: InputDecoration(
                labelText: l10n?.bloodGroupLabel ?? 'Blood Group',
                prefixIcon: const Icon(Icons.bloodtype_outlined),
                border: const OutlineInputBorder(),
              ),
              items: _bloodGroups.map((bg) {
                return DropdownMenuItem(value: bg, child: Text(bg));
              }).toList(),
              onChanged: (val) => setState(() => _bloodGroup = val),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('profile_edit_height_field'),
                    controller: _heightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: l10n?.heightCmLabel ?? 'Height (cm)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const Key('profile_edit_weight_field'),
                    controller: _weightController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: l10n?.weightKgLabel ?? 'Weight (kg)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('profile_edit_emergency_field'),
              controller: _emergencyContactController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText:
                    l10n?.emergencyContactLabel ?? 'Emergency Contact Phone',
                prefixIcon: const Icon(Icons.contact_phone_outlined),
                border: const OutlineInputBorder(),
              ),
            ),
          ] else if (role == 'guardian') ...[
            Text(
              l10n?.contactInfo ?? 'Contact Information',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('profile_edit_whatsapp_field'),
              controller: _whatsappController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: l10n?.whatsappNumberLabel ?? 'WhatsApp Number',
                prefixIcon: const Icon(Icons.chat_bubble_outline_rounded),
                border: const OutlineInputBorder(),
              ),
            ),
          ] else if (role == 'doctor') ...[
            Text(
              l10n?.professionalInfo ?? 'Professional Information',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('profile_edit_bmdc_field'),
              controller: _bmdcController,
              decoration: InputDecoration(
                labelText: l10n?.bmdcNumberLabel ?? 'BMDC Registration Number',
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
            TextFormField(
              key: const Key('profile_edit_specialty_field'),
              controller: _specialtyController,
              decoration: InputDecoration(
                labelText: l10n?.specialtyLabel ?? 'Medical Specialty',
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
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: const Key('profile_edit_city_field'),
                    controller: _cityController,
                    decoration: InputDecoration(
                      labelText: l10n?.cityLabel ?? 'City',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    key: const Key('profile_edit_area_field'),
                    controller: _areaController,
                    decoration: InputDecoration(
                      labelText: l10n?.areaLabel ?? 'Area',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('profile_edit_chamber_field'),
              controller: _chamberController,
              decoration: InputDecoration(
                labelText:
                    l10n?.chamberAddressLabel ?? 'Chamber / Hospital Address',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('profile_edit_fee_field'),
              controller: _feeController,
              decoration: InputDecoration(
                labelText: l10n?.consultationFeeLabel ?? 'Consultation Fee',
                border: const OutlineInputBorder(),
              ),
            ),
          ],

          const SizedBox(height: 32),

          // Save / Cancel buttons
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  key: const Key('profile_save_button'),
                  onPressed: _isLoading ? null : () => _saveProfile(role),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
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
                      : Text(l10n?.saveChanges ?? 'Save Changes'),
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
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
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(l10n?.cancel ?? 'Cancel'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final session = ref.watch(sessionProvider);
    final profile = session.userProfile;
    final role = profile?.role ?? 'patient';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.profileTitle ?? 'My Profile'),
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
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                    horizontal: 20.0, vertical: 16.0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Profile Header Card
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer
                                .withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: theme.colorScheme.primary
                                  .withValues(alpha: 0.15),
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: theme.colorScheme.primary,
                                child: Text(
                                  profile.name.isNotEmpty
                                      ? profile.name[0].toUpperCase()
                                      : 'U',
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                    color: theme.colorScheme.onPrimary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      profile.name,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        _buildRoleBadge(role, theme, l10n),
                                        if (role == 'doctor' &&
                                            profile.verificationStatus != null)
                                          _buildVerificationBadge(
                                            profile.verificationStatus!,
                                            theme,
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
                        const SizedBox(height: 20),

                        if (_errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.errorContainer
                                  .withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: TextStyle(
                                  color: theme.colorScheme.onErrorContainer),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        if (_isEditing)
                          _buildEditMode(role, theme, l10n)
                        else
                          _buildViewMode(profile, theme, l10n),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
