import 'package:intl/intl.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

String? resolveSpecialtyDisplayName({
  String? specialtyId,
  String? specialtyName,
  String? specialtyEn,
  String? specialtyBn,
  String? specialtyOther,
  required String locale,
  List<SpecialtyItem>? catalog,
}) {
  final isBn = locale.toLowerCase().startsWith('bn');
  final cleanedId = specialtyId?.trim();
  final cleanedOther = specialtyOther?.trim();
  final cleanedName = specialtyName?.trim();
  final cleanedEn = specialtyEn?.trim();
  final cleanedBn = specialtyBn?.trim();

  if (cleanedId != null &&
      cleanedId.toLowerCase() == 'other' &&
      cleanedOther != null &&
      cleanedOther.isNotEmpty) {
    return cleanedOther;
  }

  if (isBn && cleanedBn != null && cleanedBn.isNotEmpty) {
    return cleanedBn;
  }
  if (!isBn && cleanedEn != null && cleanedEn.isNotEmpty) {
    return cleanedEn;
  }

  final effectiveCatalog = catalog ?? kFallbackSpecialties;
  if (cleanedId != null && cleanedId.isNotEmpty) {
    final lower = cleanedId.toLowerCase();
    for (final item in effectiveCatalog) {
      if (item.id.toLowerCase() == lower) {
        return item.displayName(locale);
      }
    }
    for (final item in effectiveCatalog) {
      if (item.en.toLowerCase() == lower || item.bn.toLowerCase() == lower) {
        return item.displayName(locale);
      }
    }
  }

  if (cleanedName != null && cleanedName.isNotEmpty) {
    final lowerName = cleanedName.toLowerCase();
    for (final item in effectiveCatalog) {
      if (item.id.toLowerCase() == lowerName ||
          item.en.toLowerCase() == lowerName ||
          item.bn.toLowerCase() == lowerName) {
        return item.displayName(locale);
      }
    }
    return cleanedName;
  }

  if (cleanedEn != null && cleanedEn.isNotEmpty) return cleanedEn;
  if (cleanedBn != null && cleanedBn.isNotEmpty) return cleanedBn;
  if (cleanedId != null && cleanedId.isNotEmpty) return cleanedId;
  return null;
}

final RegExp _simpleFeePattern = RegExp(
  r'^(?:bdt|tk\.?|৳|টাকা)?\s*([\d০-৯,]+(?:\.[\d০-৯]+)?)\s*(?:bdt|tk\.?|৳|টাকা)?$',
  caseSensitive: false,
);

String? formatConsultationFee(
  String? rawFee, {
  required String locale,
}) {
  final trimmed = rawFee?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;

  final isBn = locale.toLowerCase().startsWith('bn');
  final match = _simpleFeePattern.firstMatch(trimmed);
  if (match != null) {
    final numericPart =
        normalizeBanglaDigits(match.group(1) ?? '').replaceAll(',', '');
    final value = num.tryParse(numericPart);
    if (value != null) {
      final hasDecimal = value is double && value != value.roundToDouble();
      final pattern = hasDecimal ? '#,##0.##' : '#,##0';
      final formattedNumber =
          NumberFormat(pattern, isBn ? 'bn' : 'en').format(value);
      final localizedNumber = localizeDigits(formattedNumber, locale);
      return isBn ? '$localizedNumber টাকা' : '$localizedNumber BDT';
    }
  }

  if (isBn) {
    return localizeDigits(trimmed, 'bn');
  }
  return normalizeBanglaDigits(trimmed);
}

String? formatDoctorLocation({
  String? area,
  String? city,
  required List<BdDivisionItem> divisions,
  required String locale,
}) {
  final cleanedArea = area?.trim();
  final localizedCity = displayCityName(city, divisions, locale);
  final parts = <String>[
    if (cleanedArea != null && cleanedArea.isNotEmpty) cleanedArea,
    if (localizedCity != null && localizedCity.isNotEmpty) localizedCity,
  ];
  if (parts.isEmpty) return null;
  return parts.join(', ');
}
