class InviteCodeModel {
  final String code;
  final String expiresAt;

  const InviteCodeModel({
    required this.code,
    required this.expiresAt,
  });

  factory InviteCodeModel.fromJson(Map<String, dynamic> json) {
    return InviteCodeModel(
      code: json['code'] as String? ?? '',
      expiresAt: json['expires_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'expires_at': expiresAt,
    };
  }

  DateTime? get expiresDateTime => DateTime.tryParse(expiresAt);
}

class GuardianLinkItemModel {
  final String id;
  final String patientId;
  final String name;
  final String status;
  final String createdAt;
  final String? todayStatus;

  const GuardianLinkItemModel({
    required this.id,
    this.patientId = '',
    required this.name,
    required this.status,
    required this.createdAt,
    this.todayStatus,
  });

  factory GuardianLinkItemModel.fromJson(Map<String, dynamic> json) {
    return GuardianLinkItemModel(
      id: json['id'] as String? ?? '',
      patientId: json['patient_id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      todayStatus: json['today_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      if (patientId.isNotEmpty) 'patient_id': patientId,
      'name': name,
      'status': status,
      'created_at': createdAt,
      if (todayStatus != null) 'today_status': todayStatus,
    };
  }

  bool get isPending => status.toLowerCase() == 'pending';
  bool get isActive => status.toLowerCase() == 'active';
  bool get isRevoked => status.toLowerCase() == 'revoked';
  bool get isDeclined => status.toLowerCase() == 'declined';
}

class MyGuardiansResponseModel {
  final List<GuardianLinkItemModel> guardians;

  const MyGuardiansResponseModel({
    required this.guardians,
  });

  factory MyGuardiansResponseModel.fromJson(Map<String, dynamic> json) {
    final list = json['guardians'] as List<dynamic>? ?? [];
    return MyGuardiansResponseModel(
      guardians: list
          .whereType<Map<String, dynamic>>()
          .map((item) => GuardianLinkItemModel.fromJson(item))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'guardians': guardians.map((g) => g.toJson()).toList(),
    };
  }
}

class MyPatientsResponseModel {
  final List<GuardianLinkItemModel> patients;

  const MyPatientsResponseModel({
    required this.patients,
  });

  factory MyPatientsResponseModel.fromJson(Map<String, dynamic> json) {
    final list = json['patients'] as List<dynamic>? ?? [];
    return MyPatientsResponseModel(
      patients: list
          .whereType<Map<String, dynamic>>()
          .map((item) => GuardianLinkItemModel.fromJson(item))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'patients': patients.map((p) => p.toJson()).toList(),
    };
  }
}

class GuardianLinkResponseModel {
  final String id;
  final String guardianId;
  final String patientId;
  final String guardianName;
  final String patientName;
  final String status;
  final String requestedAt;
  final String createdAt;
  final String? acceptedAt;
  final String? revokedAt;
  final String? declinedAt;

  const GuardianLinkResponseModel({
    required this.id,
    required this.guardianId,
    required this.patientId,
    required this.guardianName,
    required this.patientName,
    required this.status,
    required this.requestedAt,
    required this.createdAt,
    this.acceptedAt,
    this.revokedAt,
    this.declinedAt,
  });

  factory GuardianLinkResponseModel.fromJson(Map<String, dynamic> json) {
    return GuardianLinkResponseModel(
      id: json['id'] as String? ?? '',
      guardianId: json['guardian_id'] as String? ?? '',
      patientId: json['patient_id'] as String? ?? '',
      guardianName: json['guardian_name'] as String? ?? '',
      patientName: json['patient_name'] as String? ?? '',
      status: json['status'] as String? ?? '',
      requestedAt: json['requested_at'] as String? ?? '',
      createdAt: json['created_at'] as String? ?? '',
      acceptedAt: json['accepted_at'] as String?,
      revokedAt: json['revoked_at'] as String?,
      declinedAt: json['declined_at'] as String?,
    );
  }
}

