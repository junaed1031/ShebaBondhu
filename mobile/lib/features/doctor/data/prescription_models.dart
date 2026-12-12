const int kMaxPrescriptionItems = 10;
const int kMaxDoctorNoteLength = 500;
const int kMaxMedicineNameLength = 200;
const int kMaxDoseTextLength = 100;
const int kMaxFrequencyNoteLength = 150;
const int kMaxInstructionsLength = 300;
const int kMaxDurationDays = 365;

class PrescriptionItemPayload {
  final String medicineName;
  final String? doseText;
  final List<String>? times;
  final String? frequencyNote;
  final String? instructions;
  final int? durationDays;

  const PrescriptionItemPayload({
    required this.medicineName,
    this.doseText,
    this.times,
    this.frequencyNote,
    this.instructions,
    this.durationDays,
  });

  Map<String, dynamic> toJson() {
    final trimmedDose = doseText?.trim();
    final trimmedFreq = frequencyNote?.trim();
    final trimmedInstr = instructions?.trim();
    final cleanTimes = times
            ?.map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList() ??
        const <String>[];

    return <String, dynamic>{
      'medicine_name': medicineName.trim(),
      if (trimmedDose != null && trimmedDose.isNotEmpty)
        'dose_text': trimmedDose,
      if (cleanTimes.isNotEmpty)
        'times': cleanTimes
      else if (trimmedFreq != null && trimmedFreq.isNotEmpty)
        'frequency_note': trimmedFreq,
      if (trimmedInstr != null && trimmedInstr.isNotEmpty)
        'instructions': trimmedInstr,
      if (durationDays != null) 'duration_days': durationDays,
    };
  }
}

class PrescriptionCreatePayload {
  final List<PrescriptionItemPayload> items;
  final String? doctorNote;

  const PrescriptionCreatePayload({
    required this.items,
    this.doctorNote,
  });

  Map<String, dynamic> toJson() {
    final trimmedNote = doctorNote?.trim();
    return <String, dynamic>{
      'items': items.map((e) => e.toJson()).toList(),
      if (trimmedNote != null && trimmedNote.isNotEmpty)
        'doctor_note': trimmedNote,
    };
  }
}

class PrescriptionItemModel {
  final String id;
  final String medicineName;
  final String? doseText;
  final Object? times;
  final String? frequencyNote;
  final List<String> resolvedTimes;
  final String? instructions;
  final int? durationDays;
  final String? endDate;

  const PrescriptionItemModel({
    required this.id,
    required this.medicineName,
    this.doseText,
    this.times,
    this.frequencyNote,
    this.resolvedTimes = const [],
    this.instructions,
    this.durationDays,
    this.endDate,
  });

  List<String> get effectiveTimes {
    if (resolvedTimes.isNotEmpty) return resolvedTimes;
    final raw = times;
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return const [];
  }

  String? get rawFrequencyText {
    if (frequencyNote != null && frequencyNote!.trim().isNotEmpty) {
      return frequencyNote!.trim();
    }
    final raw = times;
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  static String? _cleanOptional(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  factory PrescriptionItemModel.fromJson(Map<String, dynamic> json) {
    final rawTimes = json['times'];
    Object? parsedTimes;
    if (rawTimes is List) {
      parsedTimes = rawTimes.map((e) => e.toString().trim()).toList();
    } else if (rawTimes is String) {
      parsedTimes = rawTimes.trim();
    }

    final rawResolved = json['resolved_times'] as List<dynamic>? ?? const [];
    final resolvedTimes = rawResolved
        .map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final rawDuration = json['duration_days'];
    final durationDays = rawDuration is int
        ? rawDuration
        : (rawDuration is num ? rawDuration.toInt() : int.tryParse('$rawDuration'));

    return PrescriptionItemModel(
      id: json['id']?.toString().trim() ?? '',
      medicineName: json['medicine_name']?.toString().trim() ?? '',
      doseText: _cleanOptional(json['dose_text']),
      times: parsedTimes,
      frequencyNote: _cleanOptional(json['frequency_note']),
      resolvedTimes: resolvedTimes,
      instructions: _cleanOptional(json['instructions']),
      durationDays: durationDays,
      endDate: _cleanOptional(json['end_date']),
    );
  }
}

class InteractionNoteModel {
  final String itemId;
  final String medicineName;
  final String activeMedicineName;
  final String severity;
  final String note;
  final String source;

  const InteractionNoteModel({
    required this.itemId,
    required this.medicineName,
    required this.activeMedicineName,
    required this.severity,
    required this.note,
    this.source = '',
  });

  factory InteractionNoteModel.fromJson(Map<String, dynamic> json) {
    return InteractionNoteModel(
      itemId: json['item_id']?.toString().trim() ?? '',
      medicineName: json['medicine_name']?.toString().trim() ?? '',
      activeMedicineName: json['active_medicine_name']?.toString().trim() ?? '',
      severity: json['severity']?.toString().trim() ?? 'info',
      note: json['note']?.toString().trim() ?? '',
      source: json['source']?.toString().trim() ?? '',
    );
  }
}

class ConfirmAddedItemModel {
  final String itemId;
  final String medicineId;
  final String medicineName;
  final String dose;
  final String frequency;
  final List<String> times;
  final String? instructions;
  final String startDate;
  final String? endDate;

  const ConfirmAddedItemModel({
    required this.itemId,
    required this.medicineId,
    required this.medicineName,
    this.dose = '',
    required this.frequency,
    this.times = const [],
    this.instructions,
    required this.startDate,
    this.endDate,
  });

  factory ConfirmAddedItemModel.fromJson(Map<String, dynamic> json) {
    final rawTimes = json['times'] as List<dynamic>? ?? const [];
    final rawInstructions = json['instructions']?.toString().trim();
    final rawEndDate = json['end_date']?.toString().trim();
    return ConfirmAddedItemModel(
      itemId: json['item_id']?.toString().trim() ?? '',
      medicineId: json['medicine_id']?.toString().trim() ?? '',
      medicineName: json['medicine_name']?.toString().trim() ?? '',
      dose: json['dose']?.toString().trim() ?? '',
      frequency: json['frequency']?.toString().trim() ?? 'once',
      times: rawTimes
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      instructions: (rawInstructions != null && rawInstructions.isNotEmpty)
          ? rawInstructions
          : null,
      startDate: json['start_date']?.toString().trim() ?? '',
      endDate:
          (rawEndDate != null && rawEndDate.isNotEmpty) ? rawEndDate : null,
    );
  }
}

class ConfirmSkippedItemModel {
  final String itemId;
  final String medicineName;
  final String status;
  final String reason;

  const ConfirmSkippedItemModel({
    required this.itemId,
    required this.medicineName,
    required this.status,
    required this.reason,
  });

  factory ConfirmSkippedItemModel.fromJson(Map<String, dynamic> json) {
    return ConfirmSkippedItemModel(
      itemId: json['item_id']?.toString().trim() ?? '',
      medicineName: json['medicine_name']?.toString().trim() ?? '',
      status: json['status']?.toString().trim() ?? 'skipped_duplicate',
      reason: json['reason']?.toString().trim() ?? '',
    );
  }
}

class PrescriptionConfirmResultModel {
  final String prescriptionId;
  final String status;
  final String confirmedAt;
  final List<String> selectedItemIds;
  final List<ConfirmAddedItemModel> added;
  final List<ConfirmSkippedItemModel> skipped;

  const PrescriptionConfirmResultModel({
    required this.prescriptionId,
    required this.status,
    required this.confirmedAt,
    this.selectedItemIds = const [],
    this.added = const [],
    this.skipped = const [],
  });

  factory PrescriptionConfirmResultModel.fromJson(Map<String, dynamic> json) {
    final rawSelected = json['selected_item_ids'] as List<dynamic>? ?? const [];
    final rawAdded = json['added'] as List<dynamic>? ?? const [];
    final rawSkipped = json['skipped'] as List<dynamic>? ?? const [];
    return PrescriptionConfirmResultModel(
      prescriptionId: json['prescription_id']?.toString().trim() ?? '',
      status: json['status']?.toString().trim() ?? 'confirmed',
      confirmedAt: json['confirmed_at']?.toString().trim() ?? '',
      selectedItemIds: rawSelected
          .map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      added: rawAdded
          .whereType<Map<String, dynamic>>()
          .map(ConfirmAddedItemModel.fromJson)
          .toList(),
      skipped: rawSkipped
          .whereType<Map<String, dynamic>>()
          .map(ConfirmSkippedItemModel.fromJson)
          .toList(),
    );
  }
}

class PrescriptionDeclineResultModel {
  final String prescriptionId;
  final String status;
  final String declinedAt;

  const PrescriptionDeclineResultModel({
    required this.prescriptionId,
    required this.status,
    required this.declinedAt,
  });

  factory PrescriptionDeclineResultModel.fromJson(Map<String, dynamic> json) {
    return PrescriptionDeclineResultModel(
      prescriptionId: json['prescription_id']?.toString().trim() ?? '',
      status: json['status']?.toString().trim() ?? 'declined',
      declinedAt: json['declined_at']?.toString().trim() ?? '',
    );
  }
}

class PrescriptionModel {
  final String id;
  final String appointmentId;
  final String patientId;
  final String doctorId;
  final String doctorName;
  final String patientName;
  final String appointmentDate;
  final List<PrescriptionItemModel> items;
  final String? doctorNote;
  final String status;
  final List<String>? selectedItemIds;
  final PrescriptionConfirmResultModel? confirmResult;
  final String? confirmedAt;
  final String? declinedAt;
  final String createdAt;
  final String updatedAt;
  final List<InteractionNoteModel> interactionNotes;
  final String? interactionAdvice;
  final String disclaimer;

  const PrescriptionModel({
    required this.id,
    required this.appointmentId,
    required this.patientId,
    required this.doctorId,
    required this.doctorName,
    required this.patientName,
    required this.appointmentDate,
    this.items = const [],
    this.doctorNote,
    required this.status,
    this.selectedItemIds,
    this.confirmResult,
    this.confirmedAt,
    this.declinedAt,
    required this.createdAt,
    required this.updatedAt,
    this.interactionNotes = const [],
    this.interactionAdvice,
    this.disclaimer = '',
  });

  bool get isSent => status == 'sent';
  bool get isConfirmed => status == 'confirmed';
  bool get isDeclined => status == 'declined';

  static String? _cleanOptional(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  factory PrescriptionModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    final rawSelected = json['selected_item_ids'] as List<dynamic>?;
    final rawConfirmResult = json['confirm_result'];
    final rawInteractions =
        json['interaction_notes'] as List<dynamic>? ?? const [];

    return PrescriptionModel(
      id: json['id']?.toString().trim() ?? '',
      appointmentId: json['appointment_id']?.toString().trim() ?? '',
      patientId: json['patient_id']?.toString().trim() ?? '',
      doctorId: json['doctor_id']?.toString().trim() ?? '',
      doctorName: json['doctor_name']?.toString().trim() ?? '',
      patientName: json['patient_name']?.toString().trim() ?? '',
      appointmentDate: json['appointment_date']?.toString().trim() ?? '',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(PrescriptionItemModel.fromJson)
          .toList(),
      doctorNote: _cleanOptional(json['doctor_note']),
      status: json['status']?.toString().trim() ?? 'sent',
      selectedItemIds: rawSelected
          ?.map((e) => e.toString().trim())
          .where((s) => s.isNotEmpty)
          .toList(),
      confirmResult: rawConfirmResult is Map<String, dynamic>
          ? PrescriptionConfirmResultModel.fromJson(rawConfirmResult)
          : null,
      confirmedAt: _cleanOptional(json['confirmed_at']),
      declinedAt: _cleanOptional(json['declined_at']),
      createdAt: json['created_at']?.toString().trim() ?? '',
      updatedAt: json['updated_at']?.toString().trim() ?? '',
      interactionNotes: rawInteractions
          .whereType<Map<String, dynamic>>()
          .map(InteractionNoteModel.fromJson)
          .toList(),
      interactionAdvice: _cleanOptional(json['interaction_advice']),
      disclaimer: json['disclaimer']?.toString().trim() ?? '',
    );
  }
}

class PrescriptionListResponseModel {
  final List<PrescriptionModel> prescriptions;
  final String? nextCursor;

  const PrescriptionListResponseModel({
    required this.prescriptions,
    this.nextCursor,
  });

  factory PrescriptionListResponseModel.fromJson(Map<String, dynamic> json) {
    final rawList = json['prescriptions'] as List<dynamic>? ?? const [];
    final rawCursor = json['next_cursor']?.toString().trim();
    return PrescriptionListResponseModel(
      prescriptions: rawList
          .whereType<Map<String, dynamic>>()
          .map(PrescriptionModel.fromJson)
          .toList(),
      nextCursor: (rawCursor != null && rawCursor.isNotEmpty) ? rawCursor : null,
    );
  }
}
