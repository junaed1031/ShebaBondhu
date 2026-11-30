import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';

void main() {
  group('mapSeverityToCard Tests', () {
    test('green and null severities return SeverityCardKind.none', () {
      final greenRes = mapSeverityToCard(severity: 'green');
      expect(greenRes.kind, equals(SeverityCardKind.none));
      expect(greenRes.showCall999, isFalse);
      expect(greenRes.showNearestHospitals, isFalse);
      expect(greenRes.showGuardianStatus, isFalse);
      expect(greenRes.showFindDoctor, isFalse);
      expect(greenRes.guardianStatus, isNull);

      final nullRes = mapSeverityToCard(severity: null);
      expect(nullRes.kind, equals(SeverityCardKind.none));
    });

    test('yellow severity returns SeverityCardKind.yellow with Find a doctor', () {
      final res = mapSeverityToCard(
        severity: 'yellow',
        reasonCode: 'persistent_symptom',
        guardianNotified: true,
        hasGuardians: true,
      );
      expect(res.kind, equals(SeverityCardKind.yellow));
      expect(res.showFindDoctor, isTrue);
      expect(res.showCall999, isFalse);
      expect(res.showNearestHospitals, isFalse);
      expect(res.showGuardianStatus, isFalse);
    });

    test('red severity maps all three guardian status states', () {
      final notified = mapSeverityToCard(
        severity: 'red',
        reasonCode: 'chest_pain',
        guardianNotified: true,
        hasGuardians: true,
      );
      expect(notified.kind, equals(SeverityCardKind.red));
      expect(notified.showCall999, isTrue);
      expect(notified.showNearestHospitals, isTrue);
      expect(notified.showGuardianStatus, isTrue);
      expect(notified.guardianStatus, equals(GuardianAlertStatusKind.notified));

      final alertFailed = mapSeverityToCard(
        severity: 'red',
        reasonCode: 'bp_crisis',
        guardianNotified: false,
        hasGuardians: true,
      );
      expect(alertFailed.kind, equals(SeverityCardKind.red));
      expect(
        alertFailed.guardianStatus,
        equals(GuardianAlertStatusKind.alertFailed),
      );

      final noGuardian = mapSeverityToCard(
        severity: 'red',
        reasonCode: 'sugar_critical',
        guardianNotified: false,
        hasGuardians: false,
      );
      expect(noGuardian.kind, equals(SeverityCardKind.red));
      expect(
        noGuardian.guardianStatus,
        equals(GuardianAlertStatusKind.noGuardian),
      );
    });

    test(
        'self_harm RED maps to SeverityCardKind.selfHarm without hospitals or guardian status',
        () {
      final byReasonCode = mapSeverityToCard(
        severity: 'red',
        reasonCode: 'self_harm',
        guardianNotified: true,
        hasGuardians: true,
      );
      expect(byReasonCode.kind, equals(SeverityCardKind.selfHarm));
      expect(byReasonCode.showCall999, isTrue);
      expect(byReasonCode.showNearestHospitals, isFalse);
      expect(byReasonCode.showGuardianStatus, isFalse);
      expect(byReasonCode.guardianStatus, isNull);
      expect(byReasonCode.showFindDoctor, isFalse);

      final byMetaReason = mapSeverityToCard(
        severity: 'RED',
        metadata: const {'reason_code': 'self_harm'},
        hasGuardians: true,
      );
      expect(byMetaReason.kind, equals(SeverityCardKind.selfHarm));
      expect(byMetaReason.showNearestHospitals, isFalse);
      expect(byMetaReason.showGuardianStatus, isFalse);

      final byRuleIds = mapSeverityToCard(
        severity: 'red',
        metadata: const {
          'rule_ids': ['self_harm'],
        },
        hasGuardians: true,
      );
      expect(byRuleIds.kind, equals(SeverityCardKind.selfHarm));
      expect(byRuleIds.showNearestHospitals, isFalse);
      expect(byRuleIds.showGuardianStatus, isFalse);
    });
  });

  group('Emergency URL Builders', () {
    test('buildCall999Uri uses tel:999', () {
      expect(EmergencyCard.buildCall999Uri().toString(), equals('tel:999'));
    });

    test('buildNearestHospitalsMapsUri encodes coordinates when present', () {
      final withCoords = EmergencyCard.buildNearestHospitalsMapsUri(
        const LocationCoordinates(lat: 23.8103, lng: 90.4125),
      );
      expect(withCoords.host, equals('www.google.com'));
      expect(withCoords.path, equals('/maps/search/'));
      expect(withCoords.queryParameters['api'], equals('1'));
      expect(
        withCoords.queryParameters['query'],
        equals('hospital near 23.8103,90.4125'),
      );

      final withoutCoords = EmergencyCard.buildNearestHospitalsMapsUri(null);
      expect(withoutCoords.queryParameters['api'], equals('1'));
      expect(withoutCoords.queryParameters['query'], equals('hospital'));
    });

    test('buildLocationPinMapsUri formats lat,lng search query', () {
      final uri = EmergencyCard.buildLocationPinMapsUri(23.8103, 90.4125);
      expect(uri.host, equals('www.google.com'));
      expect(uri.path, equals('/maps/search/'));
      expect(uri.queryParameters['api'], equals('1'));
      expect(uri.queryParameters['query'], equals('23.8103,90.4125'));
    });
  });
}
