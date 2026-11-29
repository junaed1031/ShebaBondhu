import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/features/readings/data/reading_models.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

void main() {
  group('Bangla digit normalization', () {
    test('converts all Bangla digits ০-৯ to 0-9', () {
      expect(normalizeBanglaDigits('০১২৩৪৫৬৭৮৯'), '0123456789');
    });

    test('preserves decimal points and mixed ASCII/Bangla digits', () {
      expect(normalizeBanglaDigits('৭.৫'), '7.5');
      expect(normalizeBanglaDigits('১2.৩4'), '12.34');
      expect(normalizeBanglaDigits('  ১৮০  '), '  180  ');
    });

    test('parseNormalizedDouble and parseNormalizedInt handle Bangla digits', () {
      expect(parseNormalizedDouble('  ১৮০ '), 180.0);
      expect(parseNormalizedDouble('৭.৫'), 7.5);
      expect(parseNormalizedDouble('abc'), isNull);
      expect(parseNormalizedInt('১৪০'), 140);
      expect(parseNormalizedInt('140.5'), isNull);
    });
  });

  group('Form validation per unit', () {
    test('sugar mg/dL validates inclusive range 20..600 with Bangla & English', () {
      expect(validateSugarInput('', 'mg/dL'), SugarValidationError.empty);
      expect(
        validateSugarInput('abc', 'mg/dL'),
        SugarValidationError.invalidNumber,
      );
      expect(
        validateSugarInput('19.9', 'mg/dL'),
        SugarValidationError.outOfRangeMgDl,
      );
      expect(
        validateSugarInput('১৯', 'mg/dL'),
        SugarValidationError.outOfRangeMgDl,
      );
      expect(
        validateSugarInput('600.1', 'mg/dL'),
        SugarValidationError.outOfRangeMgDl,
      );
      expect(validateSugarInput('20', 'mg/dL'), isNull);
      expect(validateSugarInput('২০', 'mg/dL'), isNull);
      expect(validateSugarInput('600', 'mg/dL'), isNull);
      expect(validateSugarInput('১৮০', 'mg/dL'), isNull);
    });

    test('sugar mmol/L validates inclusive range 1.1..33.3 with Bangla & English', () {
      expect(validateSugarInput('', 'mmol/L'), SugarValidationError.empty);
      expect(
        validateSugarInput('1.0', 'mmol/L'),
        SugarValidationError.outOfRangeMmolL,
      );
      expect(
        validateSugarInput('১.০', 'mmol/L'),
        SugarValidationError.outOfRangeMmolL,
      );
      expect(
        validateSugarInput('33.4', 'mmol/L'),
        SugarValidationError.outOfRangeMmolL,
      );
      expect(validateSugarInput('1.1', 'mmol/L'), isNull);
      expect(validateSugarInput('১.১', 'mmol/L'), isNull);
      expect(validateSugarInput('33.3', 'mmol/L'), isNull);
      expect(validateSugarInput('৭.৫', 'mmol/L'), isNull);
      // 180 is valid in mg/dL but invalid in mmol/L
      expect(
        validateSugarInput('১৮০', 'mmol/L'),
        SugarValidationError.outOfRangeMmolL,
      );
    });

    test('BP validates integer ranges and systolic > diastolic', () {
      expect(
        validateSystolicInput(''),
        BpFieldValidationError.systolicEmpty,
      );
      expect(
        validateDiastolicInput(''),
        BpFieldValidationError.diastolicEmpty,
      );
      expect(
        validateSystolicInput('120.5'),
        BpFieldValidationError.notWholeNumber,
      );
      expect(
        validateDiastolicInput('80.5'),
        BpFieldValidationError.notWholeNumber,
      );
      expect(
        validateSystolicInput('৫৯'),
        BpFieldValidationError.systolicOutOfRange,
      );
      expect(
        validateSystolicInput('301'),
        BpFieldValidationError.systolicOutOfRange,
      );
      expect(
        validateDiastolicInput('২৯'),
        BpFieldValidationError.diastolicOutOfRange,
      );
      expect(
        validateDiastolicInput('201'),
        BpFieldValidationError.diastolicOutOfRange,
      );
      expect(
        validateSystolicInput('৯০', rawDiastolic: '৯০'),
        BpFieldValidationError.systolicNotGreaterThanDiastolic,
      );
      expect(
        validateSystolicInput('80', rawDiastolic: '100'),
        BpFieldValidationError.systolicNotGreaterThanDiastolic,
      );
      expect(validateSystolicInput('১৪০', rawDiastolic: '৯০'), isNull);
      expect(validateDiastolicInput('৯০'), isNull);
    });

    test('measured_at validates [now - 30d, now + 5m]', () {
      final now = DateTime(2026, 10, 22, 12, 0);
      expect(
        validateMeasuredAt(now.add(const Duration(minutes: 4)), now: now),
        isNull,
      );
      expect(
        validateMeasuredAt(now.add(const Duration(minutes: 6)), now: now),
        MeasuredAtValidationError.inFuture,
      );
      expect(
        validateMeasuredAt(now.subtract(const Duration(days: 29)), now: now),
        isNull,
      );
      expect(
        validateMeasuredAt(
          now.subtract(const Duration(days: 30, minutes: 1)),
          now: now,
        ),
        MeasuredAtValidationError.tooOld,
      );
    });
  });

  group('Sugar conversion and intl formatting', () {
    test('converts sugar units using 1 mmol/L = 18 mg/dL', () {
      expect(convertSugarValue(180, 'mg/dL', 'mmol/L'), closeTo(10.0, 0.001));
      expect(convertSugarValue(10, 'mmol/L', 'mg/dL'), closeTo(180.0, 0.001));
      expect(convertSugarValue(7.5, 'mmol/L', 'mmol/L'), 7.5);
    });

    test('formats numbers with Bangla digits in bn and ASCII digits in en', () {
      expect(formatSugarValue(180, 'mg/dL', locale: 'bn'), '১৮০');
      expect(formatSugarValue(180, 'mg/dL', locale: 'en'), '180');
      expect(formatSugarValue(7.5, 'mmol/L', locale: 'bn'), '৭.৫');
      expect(formatBpValue(140, 90, locale: 'bn'), '১৪০/৯০');
      expect(formatBpValue(140, 90, locale: 'en'), '140/90');
    });
  });

  group('History grouping by day', () {
    test('groups readings by Asia/Dhaka date newest day and newest time first', () {
      final readings = [
        // 01:00+06:00 on Oct 22 is Oct 21 19:00 UTC — must stay on Oct 22 Dhaka!
        const ReadingModel(
          id: 'r-oct22-early',
          type: 'sugar',
          value: 140,
          unit: 'mg/dL',
          measuredAt: '2026-10-22T01:00:00+06:00',
          createdAt: '2026-10-22T01:00:00+06:00',
        ),
        const ReadingModel(
          id: 'r-oct21',
          type: 'sugar',
          value: 160,
          unit: 'mg/dL',
          measuredAt: '2026-10-21T20:00:00+06:00',
          createdAt: '2026-10-21T20:00:00+06:00',
        ),
        const ReadingModel(
          id: 'r-oct22-evening',
          type: 'sugar',
          value: 180,
          unit: 'mg/dL',
          measuredAt: '2026-10-22T19:30:00+06:00',
          createdAt: '2026-10-22T19:30:00+06:00',
        ),
      ];

      final groups = groupReadingsByDay(readings);
      expect(groups.length, 2);
      expect(groups[0].dateKey, '2026-10-22');
      expect(groups[0].readings.map((r) => r.id).toList(), [
        'r-oct22-evening',
        'r-oct22-early',
      ]);
      expect(groups[1].dateKey, '2026-10-21');
      expect(groups[1].readings.map((r) => r.id).toList(), ['r-oct21']);
    });

    test('returns empty list for empty readings', () {
      expect(groupReadingsByDay(const []), isEmpty);
    });
  });
}
