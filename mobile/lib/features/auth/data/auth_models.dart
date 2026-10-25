class RegisterRequest {
  final String name;
  final String dateOfBirth; // YYYY-MM-DD
  final String gender; // male, female, other
  final String role; // patient, guardian, doctor
  final String language; // bn, en
  final String? phone;

  const RegisterRequest({
    required this.name,
    required this.dateOfBirth,
    required this.gender,
    required this.role,
    this.language = 'bn',
    this.phone,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name.trim(),
      'date_of_birth': dateOfBirth,
      'gender': gender,
      'role': role,
      'language': language,
      if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
    };
  }
}

class UserModel {
  final String uid;
  final String? email;
  final String name;
  final String? dateOfBirth;
  final String? gender;
  final String role;
  final String language;
  final String? phone;
  final bool consentGiven;
  final String? consentGivenAt;
  final String? createdAt;
  final String? updatedAt;
  final bool isActive;
  final String? verificationStatus;

  const UserModel({
    required this.uid,
    this.email,
    required this.name,
    this.dateOfBirth,
    this.gender,
    required this.role,
    this.language = 'bn',
    this.phone,
    this.consentGiven = false,
    this.consentGivenAt,
    this.createdAt,
    this.updatedAt,
    this.isActive = true,
    this.verificationStatus,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      uid: json['uid'] as String? ?? '',
      email: json['email'] as String?,
      name: json['name'] as String? ?? '',
      dateOfBirth: json['date_of_birth']?.toString(),
      gender: json['gender'] as String?,
      role: json['role'] as String? ?? 'patient',
      language: json['language'] as String? ?? 'bn',
      phone: json['phone'] as String?,
      consentGiven: json['consent_given'] as bool? ?? false,
      consentGivenAt: json['consent_given_at']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      isActive: json['is_active'] as bool? ?? true,
      verificationStatus: json['verification_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'email': email,
      'name': name,
      'date_of_birth': dateOfBirth,
      'gender': gender,
      'role': role,
      'language': language,
      'phone': phone,
      'consent_given': consentGiven,
      'consent_given_at': consentGivenAt,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_active': isActive,
      'verification_status': verificationStatus,
    };
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? name,
    String? dateOfBirth,
    String? gender,
    String? role,
    String? language,
    String? phone,
    bool? consentGiven,
    String? consentGivenAt,
    String? createdAt,
    String? updatedAt,
    bool? isActive,
    String? verificationStatus,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      name: name ?? this.name,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      role: role ?? this.role,
      language: language ?? this.language,
      phone: phone ?? this.phone,
      consentGiven: consentGiven ?? this.consentGiven,
      consentGivenAt: consentGivenAt ?? this.consentGivenAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isActive: isActive ?? this.isActive,
      verificationStatus: verificationStatus ?? this.verificationStatus,
    );
  }
}
