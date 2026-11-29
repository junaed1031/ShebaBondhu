import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/guardian_home/data/guardian_dashboard_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';

void main() {
  group('Guardian Status Chip Mapping Tests', () {
    test('mapAdherenceStatusToChip maps green, yellow, red, and null', () {
      expect(mapAdherenceStatusToChip('green'), AdherenceChipKind.green);
      expect(mapAdherenceStatusToChip('GREEN'), AdherenceChipKind.green);
      expect(mapAdherenceStatusToChip('yellow'), AdherenceChipKind.yellow);
      expect(mapAdherenceStatusToChip('YELLOW'), AdherenceChipKind.yellow);
      expect(mapAdherenceStatusToChip('red'), AdherenceChipKind.red);
      expect(mapAdherenceStatusToChip('RED'), AdherenceChipKind.red);
      expect(mapAdherenceStatusToChip(null), AdherenceChipKind.green);
      expect(mapAdherenceStatusToChip('unknown'), AdherenceChipKind.green);
    });

    test('mapDoseStatusToChip maps pending, taken, missed, and taken late', () {
      expect(
        mapDoseStatusToChip(status: 'pending', takenLate: false),
        DoseChipKind.pending,
      );
      expect(
        mapDoseStatusToChip(status: 'taken', takenLate: false),
        DoseChipKind.taken,
      );
      expect(
        mapDoseStatusToChip(status: 'missed', takenLate: false),
        DoseChipKind.missed,
      );
      expect(
        mapDoseStatusToChip(status: 'taken', takenLate: true),
        DoseChipKind.takenLate,
      );
      expect(
        mapDoseStatusToChip(status: 'missed', takenLate: true),
        DoseChipKind.missed,
      );
    });

    test('isForbiddenError detects 403 and FORBIDDEN code only', () {
      expect(
        isForbiddenError(
          const ApiException(
            code: 'FORBIDDEN',
            message: 'Forbidden',
            statusCode: 403,
          ),
        ),
        isTrue,
      );
      expect(
        isForbiddenError(
          const ApiException(
            code: 'OTHER',
            message: 'Forbidden',
            statusCode: 403,
          ),
        ),
        isTrue,
      );
      expect(
        isForbiddenError(
          const ApiException(
            code: 'FORBIDDEN',
            message: 'Forbidden',
          ),
        ),
        isTrue,
      );
      expect(
        isForbiddenError(
          const ApiException(
            code: 'INTERNAL_ERROR',
            message: 'Server error',
            statusCode: 500,
          ),
        ),
        isFalse,
      );
      expect(isForbiddenError(Exception('generic error')), isFalse);
      expect(isForbiddenError(null), isFalse);
    });

    test('toWeeklyAdherenceResponse computes average ignoring null pct days', () {
      const model = GuardianPatientStatusModel(
        patientName: 'Rahela Begum',
        today: GuardianTodayStatusModel(
          adherenceStatus: 'yellow',
          adherencePct: 50,
          totalDoses: 2,
          takenDoses: 1,
          missedDoses: 0,
          pendingDoses: 1,
          doses: [],
        ),
        weeklyAdherence: [
          DayAdherenceModel(date: '2026-10-22', adherencePct: 50, status: 'yellow'),
          DayAdherenceModel(date: '2026-10-21', adherencePct: 100, status: 'green'),
          DayAdherenceModel(date: '2026-10-20', adherencePct: null, status: 'green'),
        ],
      );

      final weekly = model.toWeeklyAdherenceResponse();
      expect(weekly.days.length, 3);
      expect(weekly.averagePct, 75.0);
    });
  });
}
