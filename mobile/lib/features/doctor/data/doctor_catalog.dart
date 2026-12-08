import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';

const List<SpecialtyItem> kFallbackSpecialties = [
  SpecialtyItem(id: 'medicine', en: 'Medicine', bn: 'মেডিসিন'),
  SpecialtyItem(
    id: 'diabetes_endocrinology',
    en: 'Diabetes & Endocrinology',
    bn: 'ডায়াবেটিস ও এন্ডোক্রাইনোলজি',
  ),
  SpecialtyItem(
    id: 'cardiology',
    en: 'Cardiology',
    bn: 'হৃদরোগ (কার্ডিওলজি)',
  ),
  SpecialtyItem(
    id: 'neurology',
    en: 'Neurology',
    bn: 'স্নায়ুরোগ (নিউরোলজি)',
  ),
  SpecialtyItem(
    id: 'orthopedics',
    en: 'Orthopedics',
    bn: 'হাড় ও জয়েন্ট (অর্থোপেডিক্স)',
  ),
  SpecialtyItem(
    id: 'gynecology',
    en: 'Gynecology & Obstetrics',
    bn: 'স্ত্রীরোগ ও প্রসূতি (গাইনি)',
  ),
  SpecialtyItem(
    id: 'pediatrics',
    en: 'Pediatrics',
    bn: 'শিশুরোগ (পেডিয়াট্রিক্স)',
  ),
  SpecialtyItem(
    id: 'dermatology',
    en: 'Dermatology',
    bn: 'চর্ম ও যৌনরোগ (ডার্মাটোলজি)',
  ),
  SpecialtyItem(
    id: 'ent',
    en: 'ENT (Ear, Nose & Throat)',
    bn: 'নাক, কান ও গলা (ইএনটি)',
  ),
  SpecialtyItem(
    id: 'eye',
    en: 'Eye (Ophthalmology)',
    bn: 'চক্ষু (চোখ)',
  ),
  SpecialtyItem(
    id: 'psychiatry',
    en: 'Psychiatry',
    bn: 'মনোরোগ (সাইকিয়াট্রি)',
  ),
  SpecialtyItem(
    id: 'gastroenterology',
    en: 'Gastroenterology',
    bn: 'পরিপাকতন্ত্র ও লিভার (গ্যাস্ট্রোএন্টারোলজি)',
  ),
  SpecialtyItem(
    id: 'urology',
    en: 'Urology',
    bn: 'মূত্রতন্ত্র (ইউরোলজি)',
  ),
  SpecialtyItem(
    id: 'general_physician',
    en: 'General Physician',
    bn: 'সাধারণ চিকিৎসক',
  ),
  SpecialtyItem(id: 'other', en: 'Other', bn: 'অন্যান্য'),
];

const List<BdDivisionItem> kFallbackBdDivisions = [
  BdDivisionItem(
    id: 'dhaka',
    en: 'Dhaka',
    bn: 'ঢাকা',
    cities: [
      BdCityItem(
        value: 'Dhaka',
        en: 'Dhaka',
        bn: 'ঢাকা',
        divisionId: 'dhaka',
        divisionEn: 'Dhaka',
        divisionBn: 'ঢাকা',
      ),
      BdCityItem(
        value: 'Gazipur',
        en: 'Gazipur',
        bn: 'গাজীপুর',
        divisionId: 'dhaka',
        divisionEn: 'Dhaka',
        divisionBn: 'ঢাকা',
      ),
      BdCityItem(
        value: 'Narayanganj',
        en: 'Narayanganj',
        bn: 'নারায়ণগঞ্জ',
        divisionId: 'dhaka',
        divisionEn: 'Dhaka',
        divisionBn: 'ঢাকা',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'chattogram',
    en: 'Chattogram',
    bn: 'চট্টগ্রাম',
    cities: [
      BdCityItem(
        value: 'Chattogram',
        en: 'Chattogram',
        bn: 'চট্টগ্রাম',
        divisionId: 'chattogram',
        divisionEn: 'Chattogram',
        divisionBn: 'চট্টগ্রাম',
      ),
      BdCityItem(
        value: "Cox's Bazar",
        en: "Cox's Bazar",
        bn: 'কক্সবাজার',
        divisionId: 'chattogram',
        divisionEn: 'Chattogram',
        divisionBn: 'চট্টগ্রাম',
      ),
      BdCityItem(
        value: 'Cumilla',
        en: 'Cumilla',
        bn: 'কুমিল্লা',
        divisionId: 'chattogram',
        divisionEn: 'Chattogram',
        divisionBn: 'চট্টগ্রাম',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'rajshahi',
    en: 'Rajshahi',
    bn: 'রাজশাহী',
    cities: [
      BdCityItem(
        value: 'Rajshahi',
        en: 'Rajshahi',
        bn: 'রাজশাহী',
        divisionId: 'rajshahi',
        divisionEn: 'Rajshahi',
        divisionBn: 'রাজশাহী',
      ),
      BdCityItem(
        value: 'Bogura',
        en: 'Bogura',
        bn: 'বগুড়া',
        divisionId: 'rajshahi',
        divisionEn: 'Rajshahi',
        divisionBn: 'রাজশাহী',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'khulna',
    en: 'Khulna',
    bn: 'খুলনা',
    cities: [
      BdCityItem(
        value: 'Khulna',
        en: 'Khulna',
        bn: 'খুলনা',
        divisionId: 'khulna',
        divisionEn: 'Khulna',
        divisionBn: 'খুলনা',
      ),
      BdCityItem(
        value: 'Jashore',
        en: 'Jashore',
        bn: 'যশোর',
        divisionId: 'khulna',
        divisionEn: 'Khulna',
        divisionBn: 'খুলনা',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'sylhet',
    en: 'Sylhet',
    bn: 'সিলেট',
    cities: [
      BdCityItem(
        value: 'Sylhet',
        en: 'Sylhet',
        bn: 'সিলেট',
        divisionId: 'sylhet',
        divisionEn: 'Sylhet',
        divisionBn: 'সিলেট',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'barishal',
    en: 'Barishal',
    bn: 'বরিশাল',
    cities: [
      BdCityItem(
        value: 'Barishal',
        en: 'Barishal',
        bn: 'বরিশাল',
        divisionId: 'barishal',
        divisionEn: 'Barishal',
        divisionBn: 'বরিশাল',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'rangpur',
    en: 'Rangpur',
    bn: 'রংপুর',
    cities: [
      BdCityItem(
        value: 'Rangpur',
        en: 'Rangpur',
        bn: 'রংপুর',
        divisionId: 'rangpur',
        divisionEn: 'Rangpur',
        divisionBn: 'রংপুর',
      ),
    ],
  ),
  BdDivisionItem(
    id: 'mymensingh',
    en: 'Mymensingh',
    bn: 'ময়মনসিংহ',
    cities: [
      BdCityItem(
        value: 'Mymensingh',
        en: 'Mymensingh',
        bn: 'ময়মনসিংহ',
        divisionId: 'mymensingh',
        divisionEn: 'Mymensingh',
        divisionBn: 'ময়মনসিংহ',
      ),
    ],
  ),
];

List<SpecialtyItem> parseSpecialtiesJson(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('specialties.json root must be an object');
  }
  final list = decoded['specialties'];
  if (list is! List) {
    throw const FormatException('specialties.json must contain a specialties list');
  }
  return list
      .whereType<Map<String, dynamic>>()
      .map(SpecialtyItem.fromJson)
      .where((item) => item.id.isNotEmpty)
      .toList(growable: false);
}

List<BdDivisionItem> parseBdCitiesJson(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('bd_cities.json root must be an object');
  }
  final divisionsRaw = decoded['divisions'];
  if (divisionsRaw is! List) {
    throw const FormatException('bd_cities.json must contain a divisions list');
  }
  final divisions = <BdDivisionItem>[];
  for (final divEntry in divisionsRaw.whereType<Map<String, dynamic>>()) {
    final divId = divEntry['id']?.toString().trim() ?? '';
    final divEn = divEntry['en']?.toString().trim() ?? divId;
    final divBn = divEntry['bn']?.toString().trim() ?? divEn;
    final citiesRaw = divEntry['cities'] as List<dynamic>? ?? const [];
    final cities = <BdCityItem>[];
    for (final cityEntry in citiesRaw.whereType<Map<String, dynamic>>()) {
      final value = cityEntry['value']?.toString().trim() ?? '';
      if (value.isEmpty) continue;
      final en = cityEntry['en']?.toString().trim() ?? value;
      final bn = cityEntry['bn']?.toString().trim() ?? en;
      cities.add(
        BdCityItem(
          value: value,
          en: en,
          bn: bn,
          divisionId: divId,
          divisionEn: divEn,
          divisionBn: divBn,
        ),
      );
    }
    if (divId.isNotEmpty && cities.isNotEmpty) {
      divisions.add(
        BdDivisionItem(
          id: divId,
          en: divEn,
          bn: divBn,
          cities: List.unmodifiable(cities),
        ),
      );
    }
  }
  return List.unmodifiable(divisions);
}

List<SpecialtyItem>? _cachedSpecialties;
List<BdDivisionItem>? _cachedBdDivisions;

Future<List<SpecialtyItem>> loadSpecialtiesAsset() async {
  if (_cachedSpecialties != null) return _cachedSpecialties!;
  try {
    final raw = await rootBundle.loadString('assets/specialties.json');
    final parsed = parseSpecialtiesJson(raw);
    if (parsed.isNotEmpty) {
      _cachedSpecialties = parsed;
      return parsed;
    }
  } catch (_) {}
  return kFallbackSpecialties;
}

Future<List<BdDivisionItem>> loadBdDivisionsAsset() async {
  if (_cachedBdDivisions != null) return _cachedBdDivisions!;
  try {
    final raw = await rootBundle.loadString('assets/bd_cities.json');
    final parsed = parseBdCitiesJson(raw);
    if (parsed.isNotEmpty) {
      _cachedBdDivisions = parsed;
      return parsed;
    }
  } catch (_) {}
  return kFallbackBdDivisions;
}

List<BdCityItem> flattenBdCities(List<BdDivisionItem> divisions) {
  return [
    for (final div in divisions) ...div.cities,
  ];
}

String? matchCanonicalSpecialtyId(String? raw, List<SpecialtyItem> catalog) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  for (final item in catalog) {
    if (item.id.toLowerCase() == lower ||
        item.en.toLowerCase() == lower ||
        item.bn.toLowerCase() == lower) {
      return item.id;
    }
  }
  return null;
}

String? matchCanonicalCityValue(String? raw, List<BdDivisionItem> divisions) {
  final trimmed = raw?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  for (final div in divisions) {
    for (final city in div.cities) {
      if (city.value.toLowerCase() == lower ||
          city.en.toLowerCase() == lower ||
          city.bn.toLowerCase() == lower) {
        return city.value;
      }
    }
  }
  return null;
}

String? displayCityName(
  String? rawCity,
  List<BdDivisionItem> divisions,
  String locale,
) {
  final trimmed = rawCity?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  final lower = trimmed.toLowerCase();
  for (final div in divisions) {
    for (final city in div.cities) {
      if (city.value.toLowerCase() == lower ||
          city.en.toLowerCase() == lower ||
          city.bn.toLowerCase() == lower) {
        return city.displayName(locale);
      }
    }
  }
  return trimmed;
}

final specialtiesProvider = FutureProvider<List<SpecialtyItem>>(
  (ref) => loadSpecialtiesAsset(),
  retry: (retryCount, error) => null,
);

final bdDivisionsProvider = FutureProvider<List<BdDivisionItem>>(
  (ref) => loadBdDivisionsAsset(),
  retry: (retryCount, error) => null,
);
