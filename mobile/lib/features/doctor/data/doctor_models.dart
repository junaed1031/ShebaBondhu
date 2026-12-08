class SpecialtyItem {
  final String id;
  final String en;
  final String bn;

  const SpecialtyItem({
    required this.id,
    required this.en,
    required this.bn,
  });

  String displayName(String locale) {
    final isBn = locale.toLowerCase().startsWith('bn');
    if (isBn) {
      return bn.trim().isNotEmpty ? bn : en;
    }
    return en.trim().isNotEmpty ? en : bn;
  }

  factory SpecialtyItem.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final en = json['en']?.toString().trim() ?? id;
    final bn = json['bn']?.toString().trim() ?? en;
    return SpecialtyItem(id: id, en: en, bn: bn);
  }
}

class BdCityItem {
  final String value;
  final String en;
  final String bn;
  final String divisionId;
  final String divisionEn;
  final String divisionBn;

  const BdCityItem({
    required this.value,
    required this.en,
    required this.bn,
    required this.divisionId,
    required this.divisionEn,
    required this.divisionBn,
  });

  String displayName(String locale) {
    final isBn = locale.toLowerCase().startsWith('bn');
    if (isBn) {
      return bn.trim().isNotEmpty ? bn : en;
    }
    return en.trim().isNotEmpty ? en : bn;
  }

  String divisionDisplayName(String locale) {
    final isBn = locale.toLowerCase().startsWith('bn');
    if (isBn) {
      return divisionBn.trim().isNotEmpty ? divisionBn : divisionEn;
    }
    return divisionEn.trim().isNotEmpty ? divisionEn : divisionBn;
  }
}

class BdDivisionItem {
  final String id;
  final String en;
  final String bn;
  final List<BdCityItem> cities;

  const BdDivisionItem({
    required this.id,
    required this.en,
    required this.bn,
    required this.cities,
  });

  String displayName(String locale) {
    final isBn = locale.toLowerCase().startsWith('bn');
    if (isBn) {
      return bn.trim().isNotEmpty ? bn : en;
    }
    return en.trim().isNotEmpty ? en : bn;
  }
}

class PublicDoctorModel {
  final String id;
  final String name;
  final String? specialty;
  final String? specialtyName;
  final String? specialtyEn;
  final String? specialtyBn;
  final String? city;
  final String? area;
  final String? chamberAddress;
  final String? consultationFee;

  const PublicDoctorModel({
    required this.id,
    required this.name,
    this.specialty,
    this.specialtyName,
    this.specialtyEn,
    this.specialtyBn,
    this.city,
    this.area,
    this.chamberAddress,
    this.consultationFee,
  });

  static String? _cleanOptional(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  factory PublicDoctorModel.fromJson(Map<String, dynamic> json) {
    return PublicDoctorModel(
      id: json['id']?.toString().trim() ?? '',
      name: json['name']?.toString().trim() ?? '',
      specialty: _cleanOptional(json['specialty']),
      specialtyName: _cleanOptional(json['specialty_name']),
      specialtyEn: _cleanOptional(json['specialty_en']),
      specialtyBn: _cleanOptional(json['specialty_bn']),
      city: _cleanOptional(json['city']),
      area: _cleanOptional(json['area']),
      chamberAddress: _cleanOptional(json['chamber_address']),
      consultationFee: _cleanOptional(json['consultation_fee']),
    );
  }
}

class DoctorSearchResponseModel {
  final List<PublicDoctorModel> doctors;
  final String? nextCursor;

  const DoctorSearchResponseModel({
    required this.doctors,
    this.nextCursor,
  });

  factory DoctorSearchResponseModel.fromJson(Map<String, dynamic> json) {
    final rawDoctors = json['doctors'] as List<dynamic>? ?? const [];
    final rawCursor = json['next_cursor']?.toString().trim();
    return DoctorSearchResponseModel(
      doctors: rawDoctors
          .whereType<Map<String, dynamic>>()
          .map(PublicDoctorModel.fromJson)
          .toList(),
      nextCursor: (rawCursor != null && rawCursor.isNotEmpty) ? rawCursor : null,
    );
  }
}

class DoctorSearchFilters {
  final String? name;
  final String? specialty;
  final String? city;
  final String? area;

  const DoctorSearchFilters({
    this.name,
    this.specialty,
    this.city,
    this.area,
  });

  bool get hasActiveFilters =>
      (name != null && name!.trim().isNotEmpty) ||
      (specialty != null && specialty!.trim().isNotEmpty) ||
      (city != null && city!.trim().isNotEmpty) ||
      (area != null && area!.trim().isNotEmpty);

  static String? _clean(String? value) {
    final trimmed = value?.trim();
    return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
  }

  DoctorSearchFilters copyWith({
    String? name,
    bool clearName = false,
    String? specialty,
    bool clearSpecialty = false,
    String? city,
    bool clearCity = false,
    String? area,
    bool clearArea = false,
  }) {
    return DoctorSearchFilters(
      name: clearName ? null : _clean(name ?? this.name),
      specialty: clearSpecialty ? null : _clean(specialty ?? this.specialty),
      city: clearCity ? null : _clean(city ?? this.city),
      area: clearArea ? null : _clean(area ?? this.area),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DoctorSearchFilters &&
        other.name == name &&
        other.specialty == specialty &&
        other.city == city &&
        other.area == area;
  }

  @override
  int get hashCode => Object.hash(name, specialty, city, area);
}
