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

  // Patient-only fields
  final List<String>? conditions;
  final List<String>? allergies;
  final String? bloodGroup;
  final double? heightCm;
  final double? weightKg;
  final String? emergencyContact;

  // Guardian-only fields
  final String? whatsappNumber;

  // Doctor-only fields
  final String? specialty;
  final String? specialtyOther;
  final String? bmdcNumber;
  final String? city;
  final String? area;
  final String? chamberAddress;
  final String? consultationFee;
  final String? verifiedAt;
  final String? verifiedBy;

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
    this.conditions,
    this.allergies,
    this.bloodGroup,
    this.heightCm,
    this.weightKg,
    this.emergencyContact,
    this.whatsappNumber,
    this.specialty,
    this.specialtyOther,
    this.bmdcNumber,
    this.city,
    this.area,
    this.chamberAddress,
    this.consultationFee,
    this.verifiedAt,
    this.verifiedBy,
  });

  bool get isProfileComplete {
    switch (role) {
      case 'patient':
        return (bloodGroup != null && bloodGroup!.trim().isNotEmpty) ||
            (emergencyContact != null && emergencyContact!.trim().isNotEmpty) ||
            (conditions != null && conditions!.isNotEmpty);
      case 'guardian':
        return whatsappNumber != null && whatsappNumber!.trim().isNotEmpty;
      case 'doctor':
        return bmdcNumber != null &&
            bmdcNumber!.trim().isNotEmpty &&
            specialty != null &&
            specialty!.trim().isNotEmpty;
      default:
        return true;
    }
  }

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
      conditions: (json['conditions'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      allergies: (json['allergies'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      bloodGroup: json['blood_group'] as String?,
      heightCm: (json['height_cm'] as num?)?.toDouble(),
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      emergencyContact: json['emergency_contact'] as String?,
      whatsappNumber: json['whatsapp_number'] as String?,
      specialty: json['specialty'] as String?,
      specialtyOther: json['specialty_other'] as String?,
      bmdcNumber: json['bmdc_number'] as String?,
      city: json['city'] as String?,
      area: json['area'] as String?,
      chamberAddress: json['chamber_address'] as String?,
      consultationFee: json['consultation_fee'] as String?,
      verifiedAt: json['verified_at']?.toString(),
      verifiedBy: json['verified_by'] as String?,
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
      if (conditions != null) 'conditions': conditions,
      if (allergies != null) 'allergies': allergies,
      if (bloodGroup != null) 'blood_group': bloodGroup,
      if (heightCm != null) 'height_cm': heightCm,
      if (weightKg != null) 'weight_kg': weightKg,
      if (emergencyContact != null) 'emergency_contact': emergencyContact,
      if (whatsappNumber != null) 'whatsapp_number': whatsappNumber,
      if (specialty != null) 'specialty': specialty,
      if (specialtyOther != null) 'specialty_other': specialtyOther,
      if (bmdcNumber != null) 'bmdc_number': bmdcNumber,
      if (city != null) 'city': city,
      if (area != null) 'area': area,
      if (chamberAddress != null) 'chamber_address': chamberAddress,
      if (consultationFee != null) 'consultation_fee': consultationFee,
      if (verifiedAt != null) 'verified_at': verifiedAt,
      if (verifiedBy != null) 'verified_by': verifiedBy,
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
    List<String>? conditions,
    List<String>? allergies,
    String? bloodGroup,
    double? heightCm,
    double? weightKg,
    String? emergencyContact,
    String? whatsappNumber,
    String? specialty,
    String? specialtyOther,
    String? bmdcNumber,
    String? city,
    String? area,
    String? chamberAddress,
    String? consultationFee,
    String? verifiedAt,
    String? verifiedBy,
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
      conditions: conditions ?? this.conditions,
      allergies: allergies ?? this.allergies,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      whatsappNumber: whatsappNumber ?? this.whatsappNumber,
      specialty: specialty ?? this.specialty,
      specialtyOther: specialtyOther ?? this.specialtyOther,
      bmdcNumber: bmdcNumber ?? this.bmdcNumber,
      city: city ?? this.city,
      area: area ?? this.area,
      chamberAddress: chamberAddress ?? this.chamberAddress,
      consultationFee: consultationFee ?? this.consultationFee,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
    );
  }
}

