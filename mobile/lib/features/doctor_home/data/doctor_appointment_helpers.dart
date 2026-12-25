import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

DateTime defaultConfirmDateTime(AppointmentModel appt, DateTime nowDhaka) {
  final parsedDate = appt.preferredDateValue;
  final year = parsedDate?.year ?? nowDhaka.year;
  final month = parsedDate?.month ?? nowDhaka.month;
  final day = parsedDate?.day ?? nowDhaka.day;

  int hour = 10;
  int minute = 0;

  final rawTime = appt.preferredTime?.trim().toLowerCase() ?? '';
  if (rawTime == 'morning') {
    hour = 9;
    minute = 0;
  } else if (rawTime == 'afternoon') {
    hour = 15;
    minute = 0;
  } else if (rawTime == 'evening') {
    hour = 18;
    minute = 0;
  } else if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(rawTime)) {
    final parts = rawTime.split(':');
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
      hour = h;
      minute = m;
    }
  }

  return DateTime(year, month, day, hour, minute);
}

bool canDoctorViewPatientSummary({
  required AppointmentModel appointment,
  required bool isDoctorApproved,
}) {
  return isDoctorApproved &&
      appointment.status == 'confirmed' &&
      appointment.allowSummary;
}

bool isScheduledTimeInFuture(DateTime candidate, DateTime nowDhaka) {
  return candidate.isAfter(nowDhaka);
}

String formatDhakaIsoDateTime(DateTime dt) {
  final yyyy = dt.year.toString().padLeft(4, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$yyyy-$mm-${dd}T$hh:$min:00+06:00';
}

String formatPatientDemographics({
  int? age,
  String? gender,
  required AppLocalizations l10n,
  required String locale,
}) {
  final parts = <String>[];
  if (age != null && age >= 0) {
    final ageDigits = localizeDigits('$age', locale);
    parts.add(l10n.doctorPatientAgeYears(ageDigits));
  }
  final cleanedGender = gender?.trim().toLowerCase() ?? '';
  if (cleanedGender == 'male') {
    parts.add(l10n.genderMale);
  } else if (cleanedGender == 'female') {
    parts.add(l10n.genderFemale);
  } else if (cleanedGender == 'other') {
    parts.add(l10n.genderOther);
  }
  return parts.join(' • ');
}

String mapDoctorAppointmentError(Object error, AppLocalizations l10n) {
  if (error is ApiException) {
    final code = error.code.trim().toUpperCase();
    if (code == 'INVALID_TRANSITION' || error.statusCode == 409) {
      if (error.details.containsKey('scheduled_at') &&
          error.details['scheduled_at'] != null) {
        return l10n.doctorErrorCompleteBeforeScheduledTime;
      }
      return l10n.doctorErrorInvalidTransition;
    }
    if (code == 'FORBIDDEN' || error.statusCode == 403) {
      return l10n.doctorErrorNotApproved;
    }
    if (code == 'VALIDATION_ERROR' || error.statusCode == 422) {
      final field = error.details['field']?.toString().toLowerCase() ?? '';
      final msg = error.message.toLowerCase();
      if (field == 'scheduled_at' ||
          msg.contains('future') ||
          msg.contains('scheduled_at')) {
        return l10n.doctorErrorScheduledTimePast;
      }
      return l10n.doctorErrorValidationFailed;
    }
  }
  return l10n.doctorErrorActionFailed;
}

class PrescriptionItemDraft {
  String medicineName;
  String doseText;
  bool useExactTimes;
  List<String> times;
  String frequencyNote;
  String instructions;
  String durationDaysText;

  PrescriptionItemDraft({
    this.medicineName = '',
    this.doseText = '',
    this.useExactTimes = true,
    List<String>? times,
    this.frequencyNote = '',
    this.instructions = '',
    this.durationDaysText = '',
  }) : times = times != null ? List<String>.from(times) : <String>['08:00'];

  PrescriptionItemDraft copyWith({
    String? medicineName,
    String? doseText,
    bool? useExactTimes,
    List<String>? times,
    String? frequencyNote,
    String? instructions,
    String? durationDaysText,
  }) {
    return PrescriptionItemDraft(
      medicineName: medicineName ?? this.medicineName,
      doseText: doseText ?? this.doseText,
      useExactTimes: useExactTimes ?? this.useExactTimes,
      times: times ?? this.times,
      frequencyNote: frequencyNote ?? this.frequencyNote,
      instructions: instructions ?? this.instructions,
      durationDaysText: durationDaysText ?? this.durationDaysText,
    );
  }

  PrescriptionItemPayload toPayload() {
    final trimmedDuration = durationDaysText.trim();
    final duration =
        trimmedDuration.isEmpty ? null : int.tryParse(trimmedDuration);
    return PrescriptionItemPayload(
      medicineName: medicineName.trim(),
      doseText: doseText.trim().isEmpty ? null : doseText.trim(),
      times: useExactTimes ? List<String>.from(times) : null,
      frequencyNote:
          useExactTimes ? null : (frequencyNote.trim().isEmpty ? null : frequencyNote.trim()),
      instructions: instructions.trim().isEmpty ? null : instructions.trim(),
      durationDays: duration,
    );
  }
}

enum PrescriptionFormError {
  noItems,
  tooManyItems,
  doctorNoteTooLong,
}

enum PrescriptionItemError {
  missingMedicineName,
  medicineNameTooLong,
  doseTooLong,
  missingSchedule,
  frequencyNoteTooLong,
  instructionsTooLong,
  invalidDurationDays,
}

class PrescriptionFormValidationResult {
  final List<PrescriptionFormError> formErrors;
  final Map<int, List<PrescriptionItemError>> itemErrors;

  const PrescriptionFormValidationResult({
    this.formErrors = const [],
    this.itemErrors = const {},
  });

  bool get isValid => formErrors.isEmpty && itemErrors.isEmpty;
}

PrescriptionFormValidationResult validatePrescriptionDrafts(
  List<PrescriptionItemDraft> drafts, {
  String? doctorNote,
}) {
  final formErrors = <PrescriptionFormError>[];
  final itemErrors = <int, List<PrescriptionItemError>>{};

  if (drafts.isEmpty) {
    formErrors.add(PrescriptionFormError.noItems);
  } else if (drafts.length > kMaxPrescriptionItems) {
    formErrors.add(PrescriptionFormError.tooManyItems);
  }

  final trimmedNote = doctorNote?.trim() ?? '';
  if (trimmedNote.length > kMaxDoctorNoteLength) {
    formErrors.add(PrescriptionFormError.doctorNoteTooLong);
  }

  for (var i = 0; i < drafts.length; i++) {
    final draft = drafts[i];
    final errors = <PrescriptionItemError>[];

    final medName = draft.medicineName.trim();
    if (medName.isEmpty) {
      errors.add(PrescriptionItemError.missingMedicineName);
    } else if (medName.length > kMaxMedicineNameLength) {
      errors.add(PrescriptionItemError.medicineNameTooLong);
    }

    if (draft.doseText.trim().length > kMaxDoseTextLength) {
      errors.add(PrescriptionItemError.doseTooLong);
    }

    if (draft.useExactTimes) {
      final cleanTimes =
          draft.times.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
      if (cleanTimes.isEmpty) {
        errors.add(PrescriptionItemError.missingSchedule);
      }
    } else {
      final freq = draft.frequencyNote.trim();
      if (freq.isEmpty) {
        errors.add(PrescriptionItemError.missingSchedule);
      } else if (freq.length > kMaxFrequencyNoteLength) {
        errors.add(PrescriptionItemError.frequencyNoteTooLong);
      }
    }

    if (draft.instructions.trim().length > kMaxInstructionsLength) {
      errors.add(PrescriptionItemError.instructionsTooLong);
    }

    final durStr = draft.durationDaysText.trim();
    if (durStr.isNotEmpty) {
      final parsed = int.tryParse(durStr);
      if (parsed == null || parsed < 1 || parsed > kMaxDurationDays) {
        errors.add(PrescriptionItemError.invalidDurationDays);
      }
    }

    if (errors.isNotEmpty) {
      itemErrors[i] = errors;
    }
  }

  return PrescriptionFormValidationResult(
    formErrors: formErrors,
    itemErrors: itemErrors,
  );
}
