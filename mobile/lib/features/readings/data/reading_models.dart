// Models for health readings (blood sugar & blood pressure) matching API spec §4.

class ReadingModel {
  final String id;
  final String type; // 'sugar' | 'bp'
  final double? value;
  final String unit;
  final int? systolic;
  final int? diastolic;
  final String? context; // 'fasting' | 'after_meal' | 'random'
  final String measuredAt;
  final String? notes;
  final String createdAt;
  final String severity;
  final bool showEmergencyActions;
  final bool guardianNotified;
  final bool hasGuardians;

  const ReadingModel({
    required this.id,
    required this.type,
    this.value,
    required this.unit,
    this.systolic,
    this.diastolic,
    this.context,
    required this.measuredAt,
    this.notes,
    required this.createdAt,
    this.severity = 'green',
    this.showEmergencyActions = false,
    this.guardianNotified = false,
    this.hasGuardians = false,
  });

  factory ReadingModel.fromJson(Map<String, dynamic> json) {
    return ReadingModel(
      id: json['id'] as String? ?? '',
      type: json['type'] as String? ?? 'sugar',
      value: (json['value'] as num?)?.toDouble(),
      unit: json['unit'] as String? ?? '',
      systolic: (json['systolic'] as num?)?.toInt(),
      diastolic: (json['diastolic'] as num?)?.toInt(),
      context: json['context'] as String?,
      measuredAt: json['measured_at'] as String? ?? '',
      notes: json['notes'] as String?,
      createdAt: json['created_at'] as String? ?? '',
      severity: json['severity'] as String? ?? 'green',
      showEmergencyActions: json['show_emergency_actions'] as bool? ?? false,
      guardianNotified: json['guardian_notified'] as bool? ?? false,
      hasGuardians: json['has_guardians'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'value': value,
      'unit': unit,
      'systolic': systolic,
      'diastolic': diastolic,
      'context': context,
      'measured_at': measuredAt,
      'notes': notes,
      'created_at': createdAt,
    };
  }
}

class DiastolicStatsModel {
  final double average;
  final double min;
  final double max;

  const DiastolicStatsModel({
    required this.average,
    required this.min,
    required this.max,
  });

  factory DiastolicStatsModel.fromJson(Map<String, dynamic> json) {
    return DiastolicStatsModel(
      average: (json['average'] as num?)?.toDouble() ?? 0.0,
      min: (json['min'] as num?)?.toDouble() ?? 0.0,
      max: (json['max'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ReadingTrendModel {
  final String type;
  final String? unit;
  final int count;
  final double? average;
  final double? min;
  final double? max;
  final DiastolicStatsModel? diastolic;
  final String? direction; // 'up' | 'down' | 'stable'

  const ReadingTrendModel({
    required this.type,
    this.unit,
    required this.count,
    this.average,
    this.min,
    this.max,
    this.diastolic,
    this.direction,
  });

  factory ReadingTrendModel.fromJson(Map<String, dynamic> json) {
    return ReadingTrendModel(
      type: json['type'] as String? ?? 'sugar',
      unit: json['unit'] as String?,
      count: (json['count'] as num?)?.toInt() ?? 0,
      average: (json['average'] as num?)?.toDouble(),
      min: (json['min'] as num?)?.toDouble(),
      max: (json['max'] as num?)?.toDouble(),
      diastolic: json['diastolic'] is Map<String, dynamic>
          ? DiastolicStatsModel.fromJson(
              json['diastolic'] as Map<String, dynamic>,
            )
          : null,
      direction: json['direction'] as String?,
    );
  }
}

class ReadingListResponseModel {
  final List<ReadingModel> readings;
  final ReadingTrendModel? trend;

  const ReadingListResponseModel({
    required this.readings,
    this.trend,
  });

  factory ReadingListResponseModel.fromJson(Map<String, dynamic> json) {
    final rawReadings = json['readings'] as List<dynamic>? ?? const [];
    return ReadingListResponseModel(
      readings: rawReadings
          .whereType<Map<String, dynamic>>()
          .map(ReadingModel.fromJson)
          .toList(),
      trend: json['trend'] is Map<String, dynamic>
          ? ReadingTrendModel.fromJson(json['trend'] as Map<String, dynamic>)
          : null,
    );
  }
}

class HealthSnapshotData {
  final ReadingModel? latestSugar;
  final ReadingTrendModel? sugarTrend;
  final ReadingModel? latestBp;
  final ReadingTrendModel? bpTrend;

  const HealthSnapshotData({
    this.latestSugar,
    this.sugarTrend,
    this.latestBp,
    this.bpTrend,
  });

  bool get isEmpty => latestSugar == null && latestBp == null;
}

class ReadingDayGroup {
  final String dateKey; // YYYY-MM-DD in Asia/Dhaka
  final DateTime date;
  final List<ReadingModel> readings;

  const ReadingDayGroup({
    required this.dateKey,
    required this.date,
    required this.readings,
  });
}

class ReadingFormPrefill {
  final String type; // 'sugar' | 'bp'
  final String? sugarValue;
  final String? sugarUnit;
  final String? context;
  final String? systolic;
  final String? diastolic;
  final DateTime? measuredAt;
  final String? notes;

  const ReadingFormPrefill({
    required this.type,
    this.sugarValue,
    this.sugarUnit,
    this.context,
    this.systolic,
    this.diastolic,
    this.measuredAt,
    this.notes,
  });
}
