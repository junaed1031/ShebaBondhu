import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/date_utils.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_repository.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/doctor/providers/doctor_provider.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_detail_screen.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class AppointmentRequestScreen extends ConsumerStatefulWidget {
  final String doctorId;
  final PublicDoctorModel? initialDoctor;

  const AppointmentRequestScreen({
    super.key,
    required this.doctorId,
    this.initialDoctor,
  });

  @override
  ConsumerState<AppointmentRequestScreen> createState() =>
      _AppointmentRequestScreenState();
}

class _AppointmentRequestScreenState
    extends ConsumerState<AppointmentRequestScreen> {
  final _reasonController = TextEditingController();

  DateTime? _selectedDate;
  String? _selectedWindow; // 'morning' | 'afternoon' | 'evening'
  TimeOfDay? _selectedExactTime;
  bool _allowSummary = false;
  bool _submitting = false;
  bool _showValidationErrors = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _reasonController.addListener(_onReasonChanged);
  }

  @override
  void dispose() {
    _reasonController.removeListener(_onReasonChanged);
    _reasonController.dispose();
    super.dispose();
  }

  void _onReasonChanged() {
    if (mounted) {
      setState(() {
        if (_submitError != null) {
          _submitError = null;
        }
      });
    }
  }

  DateTime _todayDate() {
    final now = ref.read(appointmentClockProvider)();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pickDate() async {
    final today = _todayDate();
    final maxDate = today.add(const Duration(days: kMaxAppointmentAdvanceDays));
    final initial = _selectedDate != null &&
            !_selectedDate!.isBefore(today) &&
            !_selectedDate!.isAfter(maxDate)
        ? _selectedDate!
        : today;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: maxDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
        _submitError = null;
      });
    }
  }

  Future<void> _pickExactTime() async {
    final initial = _selectedExactTime ?? const TimeOfDay(hour: 10, minute: 0);
    final picked = await showAppTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedExactTime = picked;
        _selectedWindow = null;
        _submitError = null;
      });
    }
  }

  String? _resolvePreferredTimePayload() {
    if (_selectedExactTime != null) {
      return timeOfDayToStorageString(_selectedExactTime!);
    }
    return _selectedWindow;
  }

  String _mapApiError(Object error, AppLocalizations l10n) {
    if (error is ApiException) {
      switch (error.code) {
        case 'APPOINTMENT_LIMIT_REACHED':
          return l10n.appointmentErrorLimitReached;
        case 'DUPLICATE_OPEN_APPOINTMENT':
          return l10n.appointmentErrorDuplicateOpen;
        case 'NOT_FOUND':
          return l10n.appointmentErrorDoctorNotFound;
        case 'VALIDATION_ERROR':
          return l10n.appointmentErrorGeneric;
      }
    }
    return l10n.appointmentErrorGeneric;
  }

  String? _dateErrorMessage(
    List<AppointmentRequestValidationError> errors,
    AppLocalizations l10n,
  ) {
    if (errors.contains(AppointmentRequestValidationError.missingDate)) {
      return l10n.appointmentDateRequiredError;
    }
    if (errors.contains(AppointmentRequestValidationError.dateInPast) ||
        errors.contains(AppointmentRequestValidationError.dateTooFar)) {
      return l10n.appointmentDateRangeError;
    }
    return null;
  }

  String? _reasonErrorMessage(
    List<AppointmentRequestValidationError> errors,
    AppLocalizations l10n,
    String locale,
  ) {
    if (errors.contains(AppointmentRequestValidationError.emptyReason)) {
      return l10n.appointmentReasonRequiredError;
    }
    if (errors.contains(AppointmentRequestValidationError.reasonTooLong)) {
      return l10n.appointmentReasonTooLongError(
        localizeDigits('$kMaxAppointmentReasonLength', locale),
      );
    }
    return null;
  }

  Future<void> _submit(PublicDoctorModel doctor) async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final errors = validateAppointmentRequestForm(
      preferredDate: _selectedDate,
      reason: _reasonController.text,
      todayDhaka: _todayDate(),
    );

    if (errors.isNotEmpty) {
      setState(() {
        _showValidationErrors = true;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
    });

    try {
      final payload = AppointmentCreatePayload(
        doctorId: doctor.id.isNotEmpty ? doctor.id : widget.doctorId,
        preferredDate: formatDateToString(_selectedDate!),
        preferredTime: _resolvePreferredTimePayload(),
        reason: _reasonController.text.trim(),
        allowSummary: _allowSummary,
      );
      final created = await ref
          .read(appointmentRepositoryProvider)
          .createAppointment(payload);
      if (!mounted) return;

      ref.invalidate(appointmentListProvider);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.appointmentRequestSuccess)),
      );

      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.pushReplacement('/appointments/${created.id}');
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => AppointmentDetailScreen(appointmentId: created.id),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitError = _mapApiError(error, l10n);
      });
    }
  }

  Widget _buildFormContent(
    BuildContext context,
    PublicDoctorModel doctor,
    AppLocalizations l10n,
    List<SpecialtyItem> specialties,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final locale = l10n.localeName;

    final specialtyDisplay = resolveSpecialtyDisplayName(
      specialtyId: doctor.specialty,
      specialtyName: doctor.specialtyName,
      specialtyEn: doctor.specialtyEn,
      specialtyBn: doctor.specialtyBn,
      locale: locale,
      catalog: specialties,
    );

    final trimmedReasonLength = _reasonController.text.trim().length;
    final errors = _showValidationErrors
        ? validateAppointmentRequestForm(
            preferredDate: _selectedDate,
            reason: _reasonController.text,
            todayDhaka: _todayDate(),
          )
        : const <AppointmentRequestValidationError>[];

    final dateError = _dateErrorMessage(errors, l10n);
    final reasonError = _reasonErrorMessage(errors, l10n, locale);

    final dateDisplayText = _selectedDate != null
        ? formatAppointmentDate(
            formatDateToString(_selectedDate!),
            locale: locale,
          )
        : l10n.appointmentPreferredDateHint;

    final exactTimeText = _selectedExactTime != null
        ? l10n.appointmentTimeExactSelected(
            formatTime(_selectedExactTime!, locale: locale),
          )
        : l10n.appointmentTimeExact;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Doctor summary card
              AppCard(
                key: const Key('appointment_request_doctor_card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doctor.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (specialtyDisplay != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      StatusChip(
                        label: specialtyDisplay,
                        icon: Icons.medical_services_outlined,
                        variant: StatusChipVariant.info,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Preferred date picker
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.appointmentPreferredDateLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    InkWell(
                      key: const Key('appointment_date_picker_field'),
                      onTap: _submitting ? null : _pickDate,
                      borderRadius: AppRadius.buttonBorder,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.md,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLow,
                            borderRadius: AppRadius.buttonBorder,
                            border: Border.all(
                              color: dateError != null
                                  ? colorScheme.error
                                  : colorScheme.outline,
                              width: dateError != null ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.calendar_today_outlined,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Text(
                                  dateDisplayText,
                                  style: theme.textTheme.bodyLarge?.copyWith(
                                    color: _selectedDate != null
                                        ? colorScheme.onSurface
                                        : colorScheme.onSurfaceVariant,
                                    fontWeight: _selectedDate != null
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down_rounded,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (dateError != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        dateError,
                        key: const Key('appointment_date_error'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.xl),

                    // Time preference chips
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.appointmentTimePreferenceLabel,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (_selectedWindow != null || _selectedExactTime != null)
                          TextButton(
                            key: const Key('appointment_time_clear_button'),
                            onPressed: _submitting
                                ? null
                                : () {
                                    setState(() {
                                      _selectedWindow = null;
                                      _selectedExactTime = null;
                                    });
                                  },
                            child: Text(l10n.appointmentTimeClear),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        ChoiceChip(
                          key: const Key('appointment_time_chip_morning'),
                          label: Text(l10n.appointmentTimeMorning),
                          selected: _selectedWindow == 'morning',
                          onSelected: _submitting
                              ? null
                              : (selected) {
                                  setState(() {
                                    _selectedWindow =
                                        selected ? 'morning' : null;
                                    if (selected) _selectedExactTime = null;
                                  });
                                },
                        ),
                        ChoiceChip(
                          key: const Key('appointment_time_chip_afternoon'),
                          label: Text(l10n.appointmentTimeAfternoon),
                          selected: _selectedWindow == 'afternoon',
                          onSelected: _submitting
                              ? null
                              : (selected) {
                                  setState(() {
                                    _selectedWindow =
                                        selected ? 'afternoon' : null;
                                    if (selected) _selectedExactTime = null;
                                  });
                                },
                        ),
                        ChoiceChip(
                          key: const Key('appointment_time_chip_evening'),
                          label: Text(l10n.appointmentTimeEvening),
                          selected: _selectedWindow == 'evening',
                          onSelected: _submitting
                              ? null
                              : (selected) {
                                  setState(() {
                                    _selectedWindow =
                                        selected ? 'evening' : null;
                                    if (selected) _selectedExactTime = null;
                                  });
                                },
                        ),
                        ChoiceChip(
                          key: const Key('appointment_time_chip_exact'),
                          avatar: const Icon(Icons.access_time_rounded, size: 18),
                          label: Text(exactTimeText),
                          selected: _selectedExactTime != null,
                          onSelected: _submitting
                              ? null
                              : (_) => _pickExactTime(),
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpacing.xl),

                    // Reason (required, max 300 chars with counter)
                    Text(
                      l10n.appointmentReasonLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      key: const Key('appointment_reason_field'),
                      controller: _reasonController,
                      enabled: !_submitting,
                      maxLines: 4,
                      minLines: 3,
                      textInputAction: TextInputAction.newline,
                      style: theme.textTheme.bodyLarge,
                      decoration: InputDecoration(
                        hintText: l10n.appointmentReasonHint,
                        errorText: reasonError,
                        counterText: l10n.appointmentReasonCounter(
                          localizeDigits('$trimmedReasonLength', locale),
                          localizeDigits('$kMaxAppointmentReasonLength', locale),
                        ),
                        counterStyle: theme.textTheme.bodySmall?.copyWith(
                          color: trimmedReasonLength >
                                  kMaxAppointmentReasonLength
                              ? colorScheme.error
                              : colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Health summary toggle (default OFF)
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                child: SwitchListTile(
                  key: const Key('appointment_share_summary_switch'),
                  value: _allowSummary,
                  onChanged: _submitting
                      ? null
                      : (val) {
                          setState(() {
                            _allowSummary = val;
                          });
                        },
                  title: Text(
                    l10n.appointmentShareSummaryTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      l10n.appointmentShareSummarySubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),

              if (_submitError != null) ...[
                const SizedBox(height: AppSpacing.lg),
                Container(
                  key: const Key('appointment_submit_error_banner'),
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: AppRadius.buttonBorder,
                    border: Border.all(color: colorScheme.error),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _submitError!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: AppSpacing.xl),
              PrimaryButton(
                buttonKey: const Key('appointment_submit_button'),
                label: _submitting
                    ? l10n.appointmentSubmitting
                    : l10n.appointmentSubmitButton,
                icon: Icons.send_rounded,
                isLoading: _submitting,
                onPressed: _submitting ? null : () => _submit(doctor),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final specialties =
        ref.watch(specialtiesProvider).value ?? kFallbackSpecialties;

    if (widget.initialDoctor != null) {
      return Scaffold(
        appBar: AppTopBar(
          title: l10n.appointmentRequestTitle,
          showProfileButton: false,
        ),
        body: SafeArea(
          child: _buildFormContent(
            context,
            widget.initialDoctor!,
            l10n,
            specialties,
          ),
        ),
      );
    }

    final doctorAsync = ref.watch(doctorProfileProvider(widget.doctorId));

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.appointmentRequestTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: doctorAsync.when(
          loading: () => LoadingView(message: l10n.doctorProfileLoading),
          error: (_, _) => ErrorStateView(
            message: l10n.doctorProfileLoadError,
            retryLabel: l10n.retry,
            onRetry: () =>
                ref.invalidate(doctorProfileProvider(widget.doctorId)),
          ),
          data: (doctor) => _buildFormContent(
            context,
            doctor,
            l10n,
            specialties,
          ),
        ),
      ),
    );
  }
}
