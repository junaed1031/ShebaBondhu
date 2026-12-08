import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_catalog.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';
import 'package:sheba_bondhu/features/doctor/data/doctor_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/doctor_provider.dart';

class _FakeUnitDoctorRepository extends DoctorRepository {
  final Map<String?, DoctorSearchResponseModel> pages = {};
  final List<({String? specialty, String? city, String? area, String? name, String? cursor})>
      requests = [];
  Object? errorOnFirstPage;
  Object? errorOnLoadMore;

  _FakeUnitDoctorRepository() : super(apiClient: ApiClient(customDio: Dio()));

  @override
  Future<DoctorSearchResponseModel> searchDoctors({
    String? specialty,
    String? city,
    String? area,
    String? name,
    int limit = 20,
    String? cursor,
  }) async {
    requests.add((
      specialty: specialty,
      city: city,
      area: area,
      name: name,
      cursor: cursor,
    ));
    if (cursor == null && errorOnFirstPage != null) {
      throw errorOnFirstPage!;
    }
    if (cursor != null && errorOnLoadMore != null) {
      throw errorOnLoadMore!;
    }
    return pages[cursor] ?? const DoctorSearchResponseModel(doctors: []);
  }
}

void main() {
  group('Specialty & city catalog and display formatting', () {
    test('parses mobile/assets/specialties.json and displays bn/en by language',
        () {
      final raw = File('assets/specialties.json').readAsStringSync();
      final items = parseSpecialtiesJson(raw);

      expect(items.length, 15);
      final diabetes = items.firstWhere((e) => e.id == 'diabetes_endocrinology');
      expect(diabetes.displayName('en'), 'Diabetes & Endocrinology');
      expect(diabetes.displayName('bn'), 'ডায়াবেটিস ও এন্ডোক্রাইনোলজি');

      final other = items.firstWhere((e) => e.id == 'other');
      expect(other.displayName('en'), 'Other');
      expect(other.displayName('bn'), 'অন্যান্য');
    });

    test('parses mobile/assets/bd_cities.json with 8 divisions and localized cities',
        () {
      final raw = File('assets/bd_cities.json').readAsStringSync();
      final divisions = parseBdCitiesJson(raw);

      expect(divisions.length, 8);
      expect(displayCityName('Dhaka', divisions, 'en'), 'Dhaka');
      expect(displayCityName('Dhaka', divisions, 'bn'), 'ঢাকা');
      expect(displayCityName("Cox's Bazar", divisions, 'bn'), 'কক্সবাজার');
      expect(
        matchCanonicalCityValue('চট্টগ্রাম', divisions),
        'Chattogram',
      );
    });

    test('resolveSpecialtyDisplayName handles API fields, catalog, other, and legacy strings',
        () {
      expect(
        resolveSpecialtyDisplayName(
          specialtyId: 'cardiology',
          specialtyEn: 'Cardiology',
          specialtyBn: 'হৃদরোগ (কার্ডিওলজি)',
          locale: 'bn',
        ),
        'হৃদরোগ (কার্ডিওলজি)',
      );
      expect(
        resolveSpecialtyDisplayName(
          specialtyId: 'cardiology',
          specialtyEn: 'Cardiology',
          specialtyBn: 'হৃদরোগ (কার্ডিওলজি)',
          locale: 'en',
        ),
        'Cardiology',
      );
      expect(
        resolveSpecialtyDisplayName(
          specialtyId: 'other',
          specialtyOther: 'Geriatric Medicine',
          locale: 'bn',
        ),
        'Geriatric Medicine',
      );
      expect(
        resolveSpecialtyDisplayName(
          specialtyId: 'Cardiology',
          locale: 'bn',
        ),
        'হৃদরোগ (কার্ডিওলজি)',
      );
      expect(
        resolveSpecialtyDisplayName(
          specialtyId: 'Unlisted Specialty',
          locale: 'en',
        ),
        'Unlisted Specialty',
      );
    });

    test('formatConsultationFee formats currency and digits per language', () {
      expect(formatConsultationFee('800 BDT', locale: 'en'), '800 BDT');
      expect(formatConsultationFee('800 BDT', locale: 'bn'), '৮০০ টাকা');
      expect(formatConsultationFee('1200', locale: 'en'), '1,200 BDT');
      expect(formatConsultationFee('1200', locale: 'bn'), '১,২০০ টাকা');
      expect(formatConsultationFee('৳৮০০', locale: 'bn'), '৮০০ টাকা');
      expect(formatConsultationFee('৳৮০০', locale: 'en'), '800 BDT');
      expect(
        formatConsultationFee('800 BDT (follow-up 500)', locale: 'bn'),
        '৮০০ BDT (follow-up ৫০০)',
      );
    });
  });

  group('DoctorSearchNotifier', () {
    test('applies filters, paginates without duplicates, and handles errors + retry',
        () async {
      final repo = _FakeUnitDoctorRepository()
        ..pages[null] = const DoctorSearchResponseModel(
          doctors: [
            PublicDoctorModel(id: 'd1', name: 'Dr. Amina'),
            PublicDoctorModel(id: 'd2', name: 'Dr. Bashir'),
          ],
          nextCursor: 'd2',
        )
        ..pages['d2'] = const DoctorSearchResponseModel(
          doctors: [
            PublicDoctorModel(id: 'd2', name: 'Dr. Bashir'), // duplicate guard
            PublicDoctorModel(id: 'd3', name: 'Dr. Farhana'),
          ],
          nextCursor: null,
        );

      final container = ProviderContainer(
        overrides: [
          doctorRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      // Keep autoDispose provider alive for test duration
      final sub = container.listen(doctorSearchProvider(false), (_, _) {});
      addTearDown(sub.close);

      final initial = await container.read(doctorSearchProvider(false).future);
      expect(initial.doctors.map((d) => d.id), ['d1', 'd2']);
      expect(initial.hasMore, isTrue);

      // Load more error -> sets loadMoreError without discarding page 1
      repo.errorOnLoadMore = const ApiException(
        code: 'NETWORK_ERROR',
        message: 'Offline',
      );
      await container.read(doctorSearchProvider(false).notifier).loadMore();
      final afterLoadMoreErr = container.read(doctorSearchProvider(false)).value!;
      expect(afterLoadMoreErr.doctors.length, 2);
      expect(afterLoadMoreErr.loadMoreError, isNotNull);

      // Retry loadMore -> succeeds and deduplicates
      repo.errorOnLoadMore = null;
      await container.read(doctorSearchProvider(false).notifier).loadMore();
      final afterLoadMoreOk = container.read(doctorSearchProvider(false)).value!;
      expect(afterLoadMoreOk.doctors.map((d) => d.id), ['d1', 'd2', 'd3']);
      expect(afterLoadMoreOk.hasMore, isFalse);
      expect(afterLoadMoreOk.loadMoreError, isNull);

      // Apply filters -> resets cursor and passes filter params
      await container.read(doctorSearchProvider(false).notifier).applyFilters(
            const DoctorSearchFilters(
              name: 'Nasrin',
              specialty: 'medicine',
              city: 'Dhaka',
              area: 'Dhanmondi',
            ),
          );
      final lastReq = repo.requests.last;
      expect(lastReq.name, 'Nasrin');
      expect(lastReq.specialty, 'medicine');
      expect(lastReq.city, 'Dhaka');
      expect(lastReq.area, 'Dhanmondi');
      expect(lastReq.cursor, isNull);

      // Clear filters -> resets filters
      await container.read(doctorSearchProvider(false).notifier).clearFilters();
      final afterClear = container.read(doctorSearchProvider(false)).value!;
      expect(afterClear.filters.hasActiveFilters, isFalse);
    });
  });
}
