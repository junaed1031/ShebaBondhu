import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sheba_bondhu/features/chat/data/action_card_prefill.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('bn');
  });

  group('Chat action models JSON parsing', () {
    test('SendMessageResponseModel parses pending_action and fallback pending_tool', () {
      final response = SendMessageResponseModel.fromJson({
        'session_id': 'sess-1',
        'user_message': {
          'id': 'u-1',
          'role': 'user',
          'content': 'Add Metformin 500mg morning and night',
          'created_at': '2026-12-06T10:00:00+06:00',
        },
        'assistant_message': {
          'id': 'a-1',
          'role': 'assistant',
          'content': 'Please review the details below.',
          'severity': 'green',
          'metadata': {
            'reason_code': 'propose_add_medicine',
            'pending_action_id': 'act-1',
            'pending_tool': 'add_medicine',
          },
          'created_at': '2026-12-06T10:00:01+06:00',
        },
        'severity': 'green',
        'reason_code': 'propose_add_medicine',
        'pending_action': {
          'id': 'act-1',
          'title': 'Add Medicine',
          'fields': [
            {'label': 'Name', 'value': 'Metformin'},
            {'label': 'Dose', 'value': '500mg'},
            {'label': 'Times', 'value': '8:00 AM (suggested), 9:00 PM (suggested)'},
          ],
          'warnings': ['Interaction check: confirm with doctor'],
          'expires_at': '2026-12-06T10:10:00+06:00',
        },
      });

      expect(response.pendingAction, isNotNull);
      expect(response.pendingAction!.id, 'act-1');
      expect(response.pendingAction!.title, 'Add Medicine');
      expect(response.pendingAction!.tool, 'add_medicine');
      expect(response.pendingAction!.supportsEdit, isTrue);
      expect(response.pendingAction!.fields.length, 3);
      expect(response.pendingAction!.warnings, ['Interaction check: confirm with doctor']);
      expect(response.pendingAction!.expiresAtUtc, isNotNull);
    });

    test('ConfirmActionResponseModel and CancelActionResponseModel parse cleanly', () {
      final confirm = ConfirmActionResponseModel.fromJson({
        'action_id': 'act-2',
        'status': 'confirmed',
        'session_id': 'sess-1',
        'result': {
          'message': 'Recorded blood sugar: 450 mg/dL.',
          'items': [
            {'reading_id': 'read-1', 'type': 'sugar', 'severity': 'red'},
          ],
        },
        'assistant_message': {
          'id': 'a-2',
          'role': 'assistant',
          'content': 'Recorded blood sugar: 450 mg/dL.',
          'severity': 'red',
          'metadata': {'action_id': 'act-2', 'action_status': 'confirmed'},
          'created_at': '2026-12-06T10:01:00+06:00',
        },
        'severity': 'red',
        'show_emergency_actions': true,
        'guardian_notified': true,
        'has_guardians': true,
      });

      expect(confirm.severity, 'red');
      expect(confirm.showEmergencyActions, isTrue);
      expect(confirm.guardianNotified, isTrue);
      expect(confirm.hasGuardians, isTrue);
      expect(confirm.result.items.first['reading_id'], 'read-1');

      final cancel = CancelActionResponseModel.fromJson({
        'action_id': 'act-2',
        'status': 'cancelled',
        'session_id': 'sess-1',
        'assistant_message': {
          'id': 'a-3',
          'role': 'assistant',
          'content': 'Okay, I cancelled that change.',
          'severity': 'green',
          'metadata': {'action_id': 'act-2', 'action_status': 'cancelled'},
          'created_at': '2026-12-06T10:02:00+06:00',
        },
      });
      expect(cancel.status, 'cancelled');
      expect(cancel.assistantMessage.content, 'Okay, I cancelled that change.');
    });
  });

  group('12-hour card field display formatter', () {
    test('converts 24-hour HH:MM tokens to 12-hour AM/PM while keeping existing 12-hour intact', () {
      expect(
        formatCardFieldValueForDisplay(
          'Times',
          '08:00 (suggested), 21:00 (suggested)',
          locale: 'en',
        ),
        '8:00 AM (suggested), 9:00 PM (suggested)',
      );
      expect(
        formatCardFieldValueForDisplay(
          'Times',
          '8:00 AM (suggested), 9:00 PM',
          locale: 'en',
        ),
        '8:00 AM (suggested), 9:00 PM',
      );
      final bnFormatted = formatCardFieldValueForDisplay(
        'সময়',
        '20:30',
        locale: 'bn',
      );
      expect(bnFormatted, contains('৮:৩০'));
      expect(bnFormatted, isNot(contains('20:30')));
    });
  });

  group('Medicine card prefill & merge', () {
    test('parses English add_medicine card including suggested tags and dates', () {
      const action = PendingActionModel(
        id: 'act-m1',
        title: 'Add Medicine',
        tool: 'add_medicine',
        expiresAt: '2026-12-06T10:10:00+06:00',
        fields: [
          PendingActionFieldModel(label: 'Name', value: 'Metformin'),
          PendingActionFieldModel(label: 'Dose', value: '500mg'),
          PendingActionFieldModel(
            label: 'Times',
            value: '8:00 AM (suggested), 9:00 PM (suggested)',
          ),
          PendingActionFieldModel(label: 'Instructions', value: 'After meals'),
          PendingActionFieldModel(
            label: 'Start/End date',
            value: '2026-12-06 to 2026-12-20',
          ),
        ],
      );

      final prefill = parseMedicinePrefillFromCard(action);
      expect(prefill.name, 'Metformin');
      expect(prefill.dose, '500mg');
      expect(prefill.frequency, 'twice');
      expect(prefill.times, ['08:00', '21:00']);
      expect(prefill.instructions, 'After meals');
      expect(prefill.startDate, '2026-12-06');
      expect(prefill.endDate, '2026-12-20');
    });

    test('parses Bangla add_medicine card and treats উল্লেখ করা হয়নি as null', () {
      const action = PendingActionModel(
        id: 'act-m2',
        title: 'নতুন ওষুধ যোগ করুন',
        tool: 'add_medicine',
        expiresAt: '2026-12-06T10:10:00+06:00',
        fields: [
          PendingActionFieldModel(label: 'নাম', value: 'নাপা'),
          PendingActionFieldModel(label: 'ডোজ', value: '৫০০মিগ্রা'),
          PendingActionFieldModel(
            label: 'সময়',
            value: '৮:০০ AM (প্রস্তাবিত), ২:০০ PM, ৯:০০ PM (প্রস্তাবিত)',
          ),
          PendingActionFieldModel(label: 'নির্দেশনা', value: 'উল্লেখ করা হয়নি'),
          PendingActionFieldModel(label: 'শুরু/শেষ তারিখ', value: 'উল্লেখ করা হয়নি'),
        ],
      );

      final prefill = parseMedicinePrefillFromCard(action);
      expect(prefill.name, 'নাপা');
      expect(prefill.dose, '৫০০মিগ্রা');
      expect(prefill.frequency, 'thrice');
      expect(prefill.times, ['08:00', '14:00', '21:00']);
      expect(prefill.instructions, isNull);
      expect(prefill.startDate, isNull);
      expect(prefill.endDate, isNull);
    });

    test('mergeMedicineUpdatePrefill overlays changed fields onto existing medicine', () {
      const existing = MedicineModel(
        id: 'med-1',
        name: 'Metformin',
        dose: '500mg',
        frequency: 'twice',
        times: ['08:00', '20:00'],
        instructions: 'After meals',
        startDate: '2026-10-01',
        isActive: true,
      );

      const action = PendingActionModel(
        id: 'act-upd',
        title: 'Update Medicine',
        tool: 'update_medicine',
        expiresAt: '2026-12-06T10:10:00+06:00',
        fields: [
          PendingActionFieldModel(label: 'Name', value: 'Metformin'),
          PendingActionFieldModel(label: 'Dose', value: '850mg'),
          PendingActionFieldModel(label: 'Times', value: '9:00 AM'),
        ],
      );

      final prefill = parseMedicinePrefillFromCard(action);
      final merged = mergeMedicineUpdatePrefill(prefill, [existing]);

      expect(merged, isNotNull);
      expect(merged!.id, 'med-1');
      expect(merged.dose, '850mg');
      expect(merged.frequency, 'once');
      expect(merged.times, ['09:00']);
      expect(merged.instructions, 'After meals');
    });
  });

  group('Reading card prefill', () {
    test('parses Bangla sugar reading card with context and measured_at', () {
      const action = PendingActionModel(
        id: 'act-r1',
        title: 'স্বাস্থ্য রিডিং সংরক্ষণ',
        tool: 'record_reading',
        expiresAt: '2026-12-06T10:10:00+06:00',
        fields: [
          PendingActionFieldModel(label: 'ধরন', value: 'ব্লাড সুগার'),
          PendingActionFieldModel(label: 'মান', value: '৭.২ mmol/L'),
          PendingActionFieldModel(label: 'অবস্থা', value: 'খালি পেটে'),
          PendingActionFieldModel(
            label: 'পরিমাপের সময়',
            value: '২০২৬-১২-০৬, ৭:৩০ AM',
          ),
          PendingActionFieldModel(label: 'নোট', value: 'সকালের রিডিং'),
        ],
      );

      final prefill = parseReadingPrefillFromCard(action);
      expect(prefill.type, 'sugar');
      expect(prefill.sugarValue, '7.2');
      expect(prefill.sugarUnit, 'mmol/L');
      expect(prefill.context, 'fasting');
      expect(prefill.measuredAt, DateTime(2026, 12, 6, 7, 30));
      expect(prefill.notes, 'সকালের রিডিং');
    });

    test('parses English blood pressure card', () {
      const action = PendingActionModel(
        id: 'act-r2',
        title: 'Record Health Reading',
        tool: 'record_reading',
        expiresAt: '2026-12-06T10:10:00+06:00',
        fields: [
          PendingActionFieldModel(label: 'Type', value: 'Blood Pressure'),
          PendingActionFieldModel(label: 'Reading', value: '145/95 mmHg'),
        ],
      );

      final prefill = parseReadingPrefillFromCard(action);
      expect(prefill.type, 'bp');
      expect(prefill.systolic, '145');
      expect(prefill.diastolic, '95');
    });
  });
}
