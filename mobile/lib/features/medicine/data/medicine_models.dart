class MedicineModel {
  final String id;
  final String name;
  final String dose;
  final String frequency;
  final List<String> times;
  final String? instructions;
  final String? prescribedBy;
  final String startDate;
  final String? endDate;
  final bool isActive;
  final String? createdAt;
  final String? updatedAt;

  const MedicineModel({
    required this.id,
    required this.name,
    required this.dose,
    required this.frequency,
    required this.times,
    this.instructions,
    this.prescribedBy,
    required this.startDate,
    this.endDate,
    required this.isActive,
    this.createdAt,
    this.updatedAt,
  });

  factory MedicineModel.fromJson(Map<String, dynamic> json) {
    return MedicineModel(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      dose: json['dose'] as String? ?? '',
      frequency: json['frequency'] as String? ?? '',
      times: (json['times'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      instructions: json['instructions'] as String?,
      prescribedBy: json['prescribed_by'] as String?,
      startDate: json['start_date'] as String? ?? '',
      endDate: json['end_date'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] as String?,
      updatedAt: json['updated_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'dose': dose,
      'frequency': frequency,
      'times': times,
      if (instructions != null && instructions!.isNotEmpty)
        'instructions': instructions,
      if (prescribedBy != null && prescribedBy!.isNotEmpty)
        'prescribed_by': prescribedBy,
      'start_date': startDate,
      if (endDate != null && endDate!.isNotEmpty) 'end_date': endDate,
      'is_active': isActive,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    };
  }

  MedicineModel copyWith({
    String? id,
    String? name,
    String? dose,
    String? frequency,
    List<String>? times,
    String? instructions,
    String? prescribedBy,
    String? startDate,
    String? endDate,
    bool? isActive,
    String? createdAt,
    String? updatedAt,
  }) {
    return MedicineModel(
      id: id ?? this.id,
      name: name ?? this.name,
      dose: dose ?? this.dose,
      frequency: frequency ?? this.frequency,
      times: times ?? this.times,
      instructions: instructions ?? this.instructions,
      prescribedBy: prescribedBy ?? this.prescribedBy,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class DoseLogModel {
  final String id;
  final String medicineId;
  final String medicineName;
  final String? dose;
  final String scheduledTime;
  final String status; // 'pending' | 'taken' | 'missed'
  final String? takenAt;
  final bool takenLate;
  final String? scheduledDate;
  final String? scheduledAt;

  const DoseLogModel({
    required this.id,
    required this.medicineId,
    required this.medicineName,
    this.dose,
    required this.scheduledTime,
    required this.status,
    this.takenAt,
    this.takenLate = false,
    this.scheduledDate,
    this.scheduledAt,
  });

  factory DoseLogModel.fromJson(Map<String, dynamic> json) {
    return DoseLogModel(
      id: json['id'] as String? ?? '',
      medicineId: json['medicine_id'] as String? ?? '',
      medicineName: json['medicine_name'] as String? ?? '',
      dose: json['dose'] as String? ?? json['medicine_dose'] as String?,
      scheduledTime: json['scheduled_time'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      takenAt: json['taken_at'] as String?,
      takenLate: json['taken_late'] as bool? ?? false,
      scheduledDate: json['scheduled_date'] as String?,
      scheduledAt: json['scheduled_at'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'medicine_id': medicineId,
      'medicine_name': medicineName,
      if (dose != null) 'dose': dose,
      'scheduled_time': scheduledTime,
      'status': status,
      'taken_at': takenAt,
      'taken_late': takenLate,
      'scheduled_date': scheduledDate,
      'scheduled_at': scheduledAt,
    };
  }

  DoseLogModel copyWith({
    String? id,
    String? medicineId,
    String? medicineName,
    String? dose,
    String? scheduledTime,
    String? status,
    String? takenAt,
    bool? takenLate,
    String? scheduledDate,
    String? scheduledAt,
  }) {
    return DoseLogModel(
      id: id ?? this.id,
      medicineId: medicineId ?? this.medicineId,
      medicineName: medicineName ?? this.medicineName,
      dose: dose ?? this.dose,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      status: status ?? this.status,
      takenAt: takenAt ?? this.takenAt,
      takenLate: takenLate ?? this.takenLate,
      scheduledDate: scheduledDate ?? this.scheduledDate,
      scheduledAt: scheduledAt ?? this.scheduledAt,
    );
  }
}

class DoseSummaryModel {
  final int total;
  final int taken;
  final int missed;
  final int pending;
  final int due;
  final int? adherencePct;
  final String adherenceStatus; // 'green' | 'yellow' | 'red'

  const DoseSummaryModel({
    required this.total,
    required this.taken,
    required this.missed,
    required this.pending,
    required this.due,
    required this.adherencePct,
    required this.adherenceStatus,
  });

  factory DoseSummaryModel.fromJson(Map<String, dynamic> json) {
    return DoseSummaryModel(
      total: json['total'] as int? ?? 0,
      taken: json['taken'] as int? ?? 0,
      missed: json['missed'] as int? ?? 0,
      pending: json['pending'] as int? ?? 0,
      due: json['due'] as int? ?? 0,
      adherencePct: json['adherence_pct'] as int?,
      adherenceStatus: json['adherence_status'] as String? ?? 'green',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'total': total,
      'taken': taken,
      'missed': missed,
      'pending': pending,
      'due': due,
      'adherence_pct': adherencePct,
      'adherence_status': adherenceStatus,
    };
  }

  DoseSummaryModel copyWith({
    int? total,
    int? taken,
    int? missed,
    int? pending,
    int? due,
    int? adherencePct,
    String? adherenceStatus,
  }) {
    return DoseSummaryModel(
      total: total ?? this.total,
      taken: taken ?? this.taken,
      missed: missed ?? this.missed,
      pending: pending ?? this.pending,
      due: due ?? this.due,
      adherencePct: adherencePct ?? this.adherencePct,
      adherenceStatus: adherenceStatus ?? this.adherenceStatus,
    );
  }
}

class TodayDosesResponseModel {
  final String date;
  final List<DoseLogModel> doses;
  final DoseSummaryModel summary;

  const TodayDosesResponseModel({
    required this.date,
    required this.doses,
    required this.summary,
  });

  factory TodayDosesResponseModel.fromJson(Map<String, dynamic> json) {
    return TodayDosesResponseModel(
      date: json['date'] as String? ?? '',
      doses: (json['doses'] as List<dynamic>?)
              ?.map((e) => DoseLogModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      summary: json['summary'] != null
          ? DoseSummaryModel.fromJson(json['summary'] as Map<String, dynamic>)
          : const DoseSummaryModel(
              total: 0,
              taken: 0,
              missed: 0,
              pending: 0,
              due: 0,
              adherencePct: 100,
              adherenceStatus: 'green',
            ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'doses': doses.map((e) => e.toJson()).toList(),
      'summary': summary.toJson(),
    };
  }

  TodayDosesResponseModel copyWith({
    String? date,
    List<DoseLogModel>? doses,
    DoseSummaryModel? summary,
  }) {
    return TodayDosesResponseModel(
      date: date ?? this.date,
      doses: doses ?? this.doses,
      summary: summary ?? this.summary,
    );
  }
}

class RecordDoseResponseModel {
  final String id;
  final String status;
  final String? takenAt;
  final bool takenLate;

  const RecordDoseResponseModel({
    required this.id,
    required this.status,
    this.takenAt,
    this.takenLate = false,
  });

  factory RecordDoseResponseModel.fromJson(Map<String, dynamic> json) {
    return RecordDoseResponseModel(
      id: json['id'] as String? ?? '',
      status: json['status'] as String? ?? 'taken',
      takenAt: json['taken_at'] as String?,
      takenLate: json['taken_late'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'status': status,
      'taken_at': takenAt,
      'taken_late': takenLate,
    };
  }
}

class DayAdherenceModel {
  final String date;
  final int? adherencePct;
  final String status; // 'green' | 'yellow' | 'red'

  const DayAdherenceModel({
    required this.date,
    this.adherencePct,
    required this.status,
  });

  factory DayAdherenceModel.fromJson(Map<String, dynamic> json) {
    return DayAdherenceModel(
      date: json['date'] as String? ?? '',
      adherencePct: json['adherence_pct'] as int?,
      status: json['status'] as String? ?? 'green',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'adherence_pct': adherencePct,
      'status': status,
    };
  }
}

class WeeklyAdherenceResponseModel {
  final List<DayAdherenceModel> days;
  final double? averagePct;

  const WeeklyAdherenceResponseModel({
    required this.days,
    this.averagePct,
  });

  factory WeeklyAdherenceResponseModel.fromJson(Map<String, dynamic> json) {
    return WeeklyAdherenceResponseModel(
      days: (json['days'] as List<dynamic>?)
              ?.map((e) => DayAdherenceModel.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      averagePct: (json['average_pct'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'days': days.map((e) => e.toJson()).toList(),
      'average_pct': averagePct,
    };
  }
}

