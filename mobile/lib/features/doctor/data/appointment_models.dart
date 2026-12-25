const int kMaxAppointmentReasonLength = 300;
const int kMaxAppointmentAdvanceDays = 60;
const List<String> kPreferredTimeWindows = <String>[
  'morning',
  'afternoon',
  'evening',
];

class AppointmentModel {
  final String id;
  final String doctorId;
  final String doctorName;
  final String? patientId;
  final String? patientName;
  final int? patientAge;
  final String? patientGender;
  final String? specialty;
  final String? specialtyName;
  final String status;
  final String preferredDate;
  final String? preferredTime;
  final String? scheduledAt;
  final String reason;
  final bool allowSummary;
  final String? statusReason;
  final String? cancelledBy;
  final String? summaryLastViewedAt;
  final String createdAt;
  final String updatedAt;

  const AppointmentModel({
    required this.id,
    required this.doctorId,
    required this.doctorName,
    this.patientId,
    this.patientName,
    this.patientAge,
    this.patientGender,
    this.specialty,
    this.specialtyName,
    required this.status,
    required this.preferredDate,
    this.preferredTime,
    this.scheduledAt,
    required this.reason,
    required this.allowSummary,
    this.statusReason,
    this.cancelledBy,
    this.summaryLastViewedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isOpen => status == 'requested' || status == 'confirmed';
  bool get isUpcoming => status == 'confirmed';
  bool get isRequest => status == 'requested';
  bool get isPast => !isOpen;
  bool get isExpired => status == 'expired';

  bool canMarkCompleted(DateTime nowDhaka) {
    final scheduled = scheduledAtDateTime;
    return status == 'confirmed' &&
        scheduled != null &&
        !nowDhaka.isBefore(scheduled);
  }

  DateTime? get scheduledAtDateTime {
    final raw = scheduledAt?.trim();
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    if (parsed.isUtc) {
      final dhaka = parsed.add(const Duration(hours: 6));
      return DateTime(
        dhaka.year,
        dhaka.month,
        dhaka.day,
        dhaka.hour,
        dhaka.minute,
        dhaka.second,
      );
    }
    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
    );
  }

  DateTime? get preferredDateValue {
    final raw = preferredDate.trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  static String? _cleanOptional(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  static int? _parseOptionalInt(dynamic raw) {
    if (raw == null || raw is bool) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim());
  }

  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    return AppointmentModel(
      id: json['id']?.toString().trim() ?? '',
      doctorId: json['doctor_id']?.toString().trim() ?? '',
      doctorName: json['doctor_name']?.toString().trim() ?? '',
      patientId: _cleanOptional(json['patient_id']),
      patientName: _cleanOptional(json['patient_name']),
      patientAge: _parseOptionalInt(json['patient_age']),
      patientGender: _cleanOptional(json['patient_gender']),
      specialty: _cleanOptional(json['specialty']),
      specialtyName: _cleanOptional(json['specialty_name']),
      status: json['status']?.toString().trim() ?? 'requested',
      preferredDate: json['preferred_date']?.toString().trim() ?? '',
      preferredTime: _cleanOptional(json['preferred_time']),
      scheduledAt: _cleanOptional(json['scheduled_at']),
      reason: json['reason']?.toString().trim() ?? '',
      allowSummary: json['allow_summary'] as bool? ?? false,
      statusReason: _cleanOptional(json['status_reason']),
      cancelledBy: _cleanOptional(json['cancelled_by']),
      summaryLastViewedAt: _cleanOptional(json['summary_last_viewed_at']),
      createdAt: json['created_at']?.toString().trim() ?? '',
      updatedAt: json['updated_at']?.toString().trim() ?? '',
    );
  }

  AppointmentModel copyWith({
    String? id,
    String? doctorId,
    String? doctorName,
    String? patientId,
    bool clearPatientId = false,
    String? patientName,
    bool clearPatientName = false,
    int? patientAge,
    bool clearPatientAge = false,
    String? patientGender,
    bool clearPatientGender = false,
    String? specialty,
    String? specialtyName,
    String? status,
    String? preferredDate,
    String? preferredTime,
    bool clearPreferredTime = false,
    String? scheduledAt,
    bool clearScheduledAt = false,
    String? reason,
    bool? allowSummary,
    String? statusReason,
    bool clearStatusReason = false,
    String? cancelledBy,
    bool clearCancelledBy = false,
    String? summaryLastViewedAt,
    bool clearSummaryLastViewedAt = false,
    String? createdAt,
    String? updatedAt,
  }) {
    return AppointmentModel(
      id: id ?? this.id,
      doctorId: doctorId ?? this.doctorId,
      doctorName: doctorName ?? this.doctorName,
      patientId: clearPatientId ? null : (patientId ?? this.patientId),
      patientName: clearPatientName ? null : (patientName ?? this.patientName),
      patientAge: clearPatientAge ? null : (patientAge ?? this.patientAge),
      patientGender:
          clearPatientGender ? null : (patientGender ?? this.patientGender),
      specialty: specialty ?? this.specialty,
      specialtyName: specialtyName ?? this.specialtyName,
      status: status ?? this.status,
      preferredDate: preferredDate ?? this.preferredDate,
      preferredTime:
          clearPreferredTime ? null : (preferredTime ?? this.preferredTime),
      scheduledAt: clearScheduledAt ? null : (scheduledAt ?? this.scheduledAt),
      reason: reason ?? this.reason,
      allowSummary: allowSummary ?? this.allowSummary,
      statusReason:
          clearStatusReason ? null : (statusReason ?? this.statusReason),
      cancelledBy: clearCancelledBy ? null : (cancelledBy ?? this.cancelledBy),
      summaryLastViewedAt: clearSummaryLastViewedAt
          ? null
          : (summaryLastViewedAt ?? this.summaryLastViewedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class AppointmentListResponseModel {
  final List<AppointmentModel> appointments;
  final String? nextCursor;

  const AppointmentListResponseModel({
    required this.appointments,
    this.nextCursor,
  });

  factory AppointmentListResponseModel.fromJson(Map<String, dynamic> json) {
    final rawList = json['appointments'] as List<dynamic>? ?? const [];
    final rawCursor = json['next_cursor']?.toString().trim();
    return AppointmentListResponseModel(
      appointments: rawList
          .whereType<Map<String, dynamic>>()
          .map(AppointmentModel.fromJson)
          .toList(),
      nextCursor: (rawCursor != null && rawCursor.isNotEmpty) ? rawCursor : null,
    );
  }
}

class AppointmentCreatePayload {
  final String doctorId;
  final String preferredDate;
  final String? preferredTime;
  final String reason;
  final bool allowSummary;

  const AppointmentCreatePayload({
    required this.doctorId,
    required this.preferredDate,
    this.preferredTime,
    required this.reason,
    this.allowSummary = false,
  });

  Map<String, dynamic> toJson() {
    final trimmedTime = preferredTime?.trim();
    return <String, dynamic>{
      'doctor_id': doctorId.trim(),
      'preferred_date': preferredDate.trim(),
      if (trimmedTime != null && trimmedTime.isNotEmpty)
        'preferred_time': trimmedTime,
      'reason': reason.trim(),
      'allow_summary': allowSummary,
    };
  }
}
