import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

enum AdherenceChipKind { green, yellow, red }

/// Maps backend adherence status ('green' | 'yellow' | 'red') to chip kind.
AdherenceChipKind mapAdherenceStatusToChip(String? status) {
  switch (status?.toLowerCase()) {
    case 'yellow':
      return AdherenceChipKind.yellow;
    case 'red':
      return AdherenceChipKind.red;
    case 'green':
    default:
      return AdherenceChipKind.green;
  }
}

enum DoseChipKind { pending, taken, missed, takenLate }

/// Maps a dose status and takenLate flag to the display chip kind.
DoseChipKind mapDoseStatusToChip({
  required String status,
  required bool takenLate,
}) {
  final normalized = status.toLowerCase();
  if (normalized == 'taken') {
    return takenLate ? DoseChipKind.takenLate : DoseChipKind.taken;
  }
  if (normalized == 'missed') {
    return DoseChipKind.missed;
  }
  return DoseChipKind.pending;
}

/// Returns true if the error represents an HTTP 403 / FORBIDDEN response.
bool isForbiddenError(Object? error) {
  return error is ApiException &&
      (error.statusCode == 403 || error.code == 'FORBIDDEN');
}

class GuardianDoseItemModel {
  final String medicineName;
  final String dose;
  final String scheduledTime;
  final String status; // 'pending' | 'taken' | 'missed' | 'skipped'
  final String? takenAt;
  final String? recordedAt;
  final bool isLate;
  final bool takenLate;
  final bool recordedAfterAlert;

  const GuardianDoseItemModel({
    required this.medicineName,
    required this.dose,
    required this.scheduledTime,
    required this.status,
    this.takenAt,
    this.recordedAt,
    bool? isLate,
    bool takenLate = false,
    this.recordedAfterAlert = false,
  })  : isLate = isLate ?? takenLate,
        takenLate = isLate ?? takenLate;

  factory GuardianDoseItemModel.fromJson(Map<String, dynamic> json) {
    final parsedIsLate =
        json['is_late'] as bool? ?? json['taken_late'] as bool? ?? false;
    return GuardianDoseItemModel(
      medicineName: json['medicine_name'] as String? ?? '',
      dose: json['dose'] as String? ?? '',
      scheduledTime: json['scheduled_time'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      takenAt: json['taken_at'] as String?,
      recordedAt: json['recorded_at'] as String?,
      isLate: parsedIsLate,
      takenLate: parsedIsLate,
      recordedAfterAlert: json['recorded_after_alert'] as bool? ?? false,
    );
  }
}

class GuardianLatestSugarModel {
  final double value;
  final String unit;
  final String? context;
  final String measuredAt;

  const GuardianLatestSugarModel({
    required this.value,
    required this.unit,
    this.context,
    required this.measuredAt,
  });

  factory GuardianLatestSugarModel.fromJson(Map<String, dynamic> json) {
    return GuardianLatestSugarModel(
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
      unit: json['unit'] as String? ?? 'mg/dL',
      context: json['context'] as String?,
      measuredAt: json['measured_at'] as String? ?? '',
    );
  }
}

class GuardianLatestBpModel {
  final int systolic;
  final int diastolic;
  final String measuredAt;

  const GuardianLatestBpModel({
    required this.systolic,
    required this.diastolic,
    required this.measuredAt,
  });

  factory GuardianLatestBpModel.fromJson(Map<String, dynamic> json) {
    return GuardianLatestBpModel(
      systolic: (json['systolic'] as num?)?.toInt() ?? 0,
      diastolic: (json['diastolic'] as num?)?.toInt() ?? 0,
      measuredAt: json['measured_at'] as String? ?? '',
    );
  }
}

class GuardianTodayStatusModel {
  final String adherenceStatus; // 'green' | 'yellow' | 'red'
  final int? adherencePct;
  final int totalDoses;
  final int takenDoses;
  final int missedDoses;
  final int pendingDoses;
  final List<GuardianDoseItemModel> doses;
  final GuardianLatestSugarModel? latestSugar;
  final GuardianLatestBpModel? latestBp;
  final bool hasEmergency;

  const GuardianTodayStatusModel({
    required this.adherenceStatus,
    this.adherencePct,
    required this.totalDoses,
    required this.takenDoses,
    required this.missedDoses,
    required this.pendingDoses,
    required this.doses,
    this.latestSugar,
    this.latestBp,
    this.hasEmergency = false,
  });

  factory GuardianTodayStatusModel.fromJson(Map<String, dynamic> json) {
    final rawDoses = json['doses'] as List<dynamic>? ?? const [];
    return GuardianTodayStatusModel(
      adherenceStatus: json['adherence_status'] as String? ?? 'green',
      adherencePct: (json['adherence_pct'] as num?)?.toInt(),
      totalDoses: (json['total_doses'] as num?)?.toInt() ?? 0,
      takenDoses: (json['taken_doses'] as num?)?.toInt() ?? 0,
      missedDoses: (json['missed_doses'] as num?)?.toInt() ?? 0,
      pendingDoses: (json['pending_doses'] as num?)?.toInt() ?? 0,
      doses: rawDoses
          .whereType<Map<String, dynamic>>()
          .map(GuardianDoseItemModel.fromJson)
          .toList(),
      latestSugar: json['latest_sugar'] is Map<String, dynamic>
          ? GuardianLatestSugarModel.fromJson(
              json['latest_sugar'] as Map<String, dynamic>,
            )
          : null,
      latestBp: json['latest_bp'] is Map<String, dynamic>
          ? GuardianLatestBpModel.fromJson(
              json['latest_bp'] as Map<String, dynamic>,
            )
          : null,
      hasEmergency: json['has_emergency'] as bool? ?? false,
    );
  }
}

class GuardianPatientStatusModel {
  final String patientName;
  final GuardianTodayStatusModel today;
  final List<DayAdherenceModel> weeklyAdherence;
  final String? whatsappCallUrl;

  const GuardianPatientStatusModel({
    required this.patientName,
    required this.today,
    required this.weeklyAdherence,
    this.whatsappCallUrl,
  });

  factory GuardianPatientStatusModel.fromJson(Map<String, dynamic> json) {
    final rawWeekly = json['weekly_adherence'] as List<dynamic>? ?? const [];
    return GuardianPatientStatusModel(
      patientName: json['patient_name'] as String? ?? '',
      today: json['today'] is Map<String, dynamic>
          ? GuardianTodayStatusModel.fromJson(
              json['today'] as Map<String, dynamic>,
            )
          : const GuardianTodayStatusModel(
              adherenceStatus: 'green',
              adherencePct: 100,
              totalDoses: 0,
              takenDoses: 0,
              missedDoses: 0,
              pendingDoses: 0,
              doses: [],
            ),
      weeklyAdherence: rawWeekly
          .whereType<Map<String, dynamic>>()
          .map(DayAdherenceModel.fromJson)
          .toList(),
      whatsappCallUrl: json['whatsapp_call_url'] as String?,
    );
  }

  WeeklyAdherenceResponseModel toWeeklyAdherenceResponse() {
    final validPcts = weeklyAdherence
        .map((d) => d.adherencePct)
        .whereType<int>()
        .toList();
    final double? averagePct = validPcts.isEmpty
        ? null
        : validPcts.reduce((a, b) => a + b) / validPcts.length;
    return WeeklyAdherenceResponseModel(
      days: weeklyAdherence,
      averagePct: averagePct,
    );
  }
}

class GuardianMissedDoseItemModel {
  final String medicineName;
  final String scheduledTime;

  const GuardianMissedDoseItemModel({
    required this.medicineName,
    required this.scheduledTime,
  });

  factory GuardianMissedDoseItemModel.fromJson(Map<String, dynamic> json) {
    return GuardianMissedDoseItemModel(
      medicineName: json['medicine_name'] as String? ?? '',
      scheduledTime: json['scheduled_time'] as String? ?? '',
    );
  }
}

class GuardianAlertLocationModel {
  final double lat;
  final double lng;

  const GuardianAlertLocationModel({
    required this.lat,
    required this.lng,
  });

  static GuardianAlertLocationModel? tryFromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final rawLat = json['lat'];
    final rawLng = json['lng'];
    if (rawLat is! num || rawLng is! num) return null;
    final lat = rawLat.toDouble();
    final lng = rawLng.toDouble();
    if (!lat.isFinite ||
        !lng.isFinite ||
        lat < -90.0 ||
        lat > 90.0 ||
        lng < -180.0 ||
        lng > 180.0) {
      return null;
    }
    return GuardianAlertLocationModel(lat: lat, lng: lng);
  }
}

class GuardianAlertLatestReadingModel {
  final Object value; // num or String (e.g., 420.0 or "190/125")
  final String unit;
  final String measuredAt;

  const GuardianAlertLatestReadingModel({
    required this.value,
    required this.unit,
    required this.measuredAt,
  });

  static GuardianAlertLatestReadingModel? tryFromJson(dynamic json) {
    if (json is! Map<String, dynamic>) return null;
    final rawValue = json['value'];
    final unit = json['unit'] as String? ?? '';
    final measuredAt = json['measured_at'] as String? ?? '';
    if (rawValue == null || unit.trim().isEmpty) return null;
    if (rawValue is! num && rawValue is! String) return null;
    return GuardianAlertLatestReadingModel(
      value: rawValue,
      unit: unit.trim(),
      measuredAt: measuredAt,
    );
  }

  String formatDisplay({
    required String locale,
    String? mmHgLabel,
  }) {
    final unitText =
        (unit == 'mmHg' && mmHgLabel != null) ? mmHgLabel : unit;
    final current = value;
    if (current is num) {
      final numText = (unit == 'mg/dL' || unit == 'mmol/L')
          ? formatSugarValue(current.toDouble(), unit, locale: locale)
          : formatReadingNumber(current, locale: locale);
      return '$numText $unitText';
    }
    final strText = localizeDigits(current.toString().trim(), locale);
    return '$strText $unitText';
  }
}

class GuardianAlertItemModel {
  final String id;
  final String type;
  final String createdAt;
  final String text;
  final String patientName;
  final List<GuardianMissedDoseItemModel>? missedDoses;
  final GuardianAlertLocationModel? location;
  final GuardianAlertLatestReadingModel? latestReading;

  const GuardianAlertItemModel({
    required this.id,
    required this.type,
    required this.createdAt,
    required this.text,
    required this.patientName,
    this.missedDoses,
    this.location,
    this.latestReading,
  });

  factory GuardianAlertItemModel.fromJson(Map<String, dynamic> json) {
    final rawMissed = json['missed_doses'];
    List<GuardianMissedDoseItemModel>? missedDoses;
    if (rawMissed is List<dynamic>) {
      missedDoses = rawMissed
          .whereType<Map<String, dynamic>>()
          .map(GuardianMissedDoseItemModel.fromJson)
          .toList();
    }
    return GuardianAlertItemModel(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      text: json['text'] as String? ?? '',
      patientName: json['patient_name'] as String? ?? '',
      missedDoses: missedDoses,
      location: GuardianAlertLocationModel.tryFromJson(json['location']),
      latestReading:
          GuardianAlertLatestReadingModel.tryFromJson(json['latest_reading']),
    );
  }
}

class GuardianAlertsResponseModel {
  final List<GuardianAlertItemModel> alerts;
  final String? nextCursor;

  const GuardianAlertsResponseModel({
    required this.alerts,
    this.nextCursor,
  });

  factory GuardianAlertsResponseModel.fromJson(Map<String, dynamic> json) {
    final rawAlerts = json['alerts'] as List<dynamic>? ?? const [];
    return GuardianAlertsResponseModel(
      alerts: rawAlerts
          .whereType<Map<String, dynamic>>()
          .map(GuardianAlertItemModel.fromJson)
          .toList(),
      nextCursor: json['next_cursor'] as String?,
    );
  }
}
