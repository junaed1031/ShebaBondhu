import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_models.dart';
import 'package:sheba_bondhu/features/doctor_home/data/doctor_appointment_helpers.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';

void main() {
  group('Doctor summary sheet validation', () {
    test('accepts allowed periods (7, 14, 30) and note up to 500 chars', () {
      for (final days in [7, 14, 30]) {
        expect(
          validateDoctorSummarySheet(days: days, note: ''),
          isEmpty,
        );
        expect(
          validateDoctorSummarySheet(days: days, note: 'a' * 500),
          isEmpty,
        );
        // Whitespace around 500 chars is trimmed
        expect(
          validateDoctorSummarySheet(days: days, note: '  ${'a' * 500}  '),
          isEmpty,
        );
      }
    });

    test('rejects invalid days and notes over 500 chars', () {
      expect(
        validateDoctorSummarySheet(days: 10, note: 'ok'),
        contains(SummarySheetValidationError.invalidDays),
      );
      expect(
        validateDoctorSummarySheet(days: 14, note: 'a' * 501),
        contains(SummarySheetValidationError.noteTooLong),
      );
    });

    test('normalizeSummaryDays defaults invalid values to 14', () {
      expect(normalizeSummaryDays(7), 7);
      expect(normalizeSummaryDays(14), 14);
      expect(normalizeSummaryDays(30), 30);
      expect(normalizeSummaryDays(null), 14);
      expect(normalizeSummaryDays(99), 14);
    });
  });

  group('PDF filename extraction', () {
    test('extracts safe filename from content-disposition header', () {
      expect(
        extractPdfFilenameFromDisposition(
          'attachment; filename="ShebaBondhu_Summary_2026-12-24.pdf"',
        ),
        'ShebaBondhu_Summary_2026-12-24.pdf',
      );
    });

    test('falls back to dated filename when header missing or unsafe', () {
      final now = DateTime(2026, 12, 24, 10, 0);
      expect(
        extractPdfFilenameFromDisposition(null, now: now),
        'ShebaBondhu_Summary_2026-12-24.pdf',
      );
      expect(
        extractPdfFilenameFromDisposition(
          'attachment; filename="../secret.pdf"',
          now: now,
        ),
        'ShebaBondhu_Summary_2026-12-24.pdf',
      );
    });
  });

  group('ApiException binary error decoding and mapPdfError', () {
    test('decodes JSON error body returned as Uint8List (ResponseType.bytes)', () {
      final payload = jsonEncode({
        'error': {
          'code': 'SUMMARY_NOT_ALLOWED',
          'message': 'Patient has not allowed summary sharing',
          'request_id': 'req-123',
        },
      });
      final dioErr = DioException(
        requestOptions: RequestOptions(path: '/appointments/a1/summary.pdf'),
        response: Response<List<int>>(
          requestOptions: RequestOptions(path: '/appointments/a1/summary.pdf'),
          statusCode: 403,
          data: Uint8List.fromList(utf8.encode(payload)),
        ),
        type: DioExceptionType.badResponse,
      );

      final parsed = ApiException.fromDioException(dioErr);
      expect(parsed.statusCode, 403);
      expect(parsed.code, 'SUMMARY_NOT_ALLOWED');
      expect(parsed.requestId, 'req-123');
    });

    test('maps PDF error codes to friendly messages in English and Bangla', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final bn = lookupAppLocalizations(const Locale('bn'));

      expect(
        mapPdfError(
          const ApiException(
            code: 'SUMMARY_NOT_ALLOWED',
            message: 'denied',
            statusCode: 403,
          ),
          en,
        ),
        en.pdfErrorSummaryNotAllowed,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'DOCTOR_NOT_VERIFIED',
            message: 'denied',
            statusCode: 403,
          ),
          en,
        ),
        en.pdfErrorDoctorNotVerified,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'APPOINTMENT_NOT_CONFIRMED',
            message: 'denied',
            statusCode: 403,
          ),
          en,
        ),
        en.pdfErrorAppointmentNotConfirmed,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'FORBIDDEN',
            message: 'denied',
            statusCode: 403,
          ),
          bn,
        ),
        bn.pdfErrorForbidden,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'RATE_LIMITED',
            message: 'too many',
            statusCode: 429,
          ),
          en,
        ),
        en.pdfErrorRateLimited,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'PDF_BUSY',
            message: 'busy',
            statusCode: 503,
          ),
          bn,
        ),
        bn.pdfErrorBusy,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'PDF_FAILED',
            message: 'failed',
            statusCode: 503,
          ),
          en,
        ),
        en.pdfErrorFailed,
      );
      expect(
        mapPdfError(
          const ApiException(
            code: 'NETWORK_ERROR',
            message: 'offline',
          ),
          bn,
        ),
        bn.pdfErrorNetwork,
      );
    });
  });

  group('Doctor Patient summary button visibility helper', () {
    AppointmentModel makeAppt({
      required String status,
      required bool allowSummary,
    }) {
      return AppointmentModel(
        id: 'appt-1',
        doctorId: 'doc-1',
        doctorName: 'Dr. Karim',
        status: status,
        preferredDate: '2026-12-25',
        reason: 'Checkup',
        allowSummary: allowSummary,
        createdAt: '2026-12-24T10:00:00+06:00',
        updatedAt: '2026-12-24T10:00:00+06:00',
      );
    }

    test('true only when approved doctor, confirmed status, and allowSummary is true', () {
      expect(
        canDoctorViewPatientSummary(
          appointment: makeAppt(status: 'confirmed', allowSummary: true),
          isDoctorApproved: true,
        ),
        isTrue,
      );
      expect(
        canDoctorViewPatientSummary(
          appointment: makeAppt(status: 'confirmed', allowSummary: true),
          isDoctorApproved: false,
        ),
        isFalse,
      );
      expect(
        canDoctorViewPatientSummary(
          appointment: makeAppt(status: 'confirmed', allowSummary: false),
          isDoctorApproved: true,
        ),
        isFalse,
      );

      for (final status in [
        'requested',
        'rejected',
        'cancelled',
        'completed',
        'expired',
      ]) {
        expect(
          canDoctorViewPatientSummary(
            appointment: makeAppt(status: status, allowSummary: true),
            isDoctorApproved: true,
          ),
          isFalse,
          reason: 'Expected false for status=$status',
        );
      }
    });
  });

  group('Model parsing for Slice 5.3 fields', () {
    test('parses doctor_suggestions, reason, and action open_summary_pdf', () {
      final res = SendMessageResponseModel.fromJson({
        'session_id': 'sess-1',
        'user_message': {
          'id': 'u-1',
          'role': 'user',
          'content': 'Make my summary',
          'created_at': '2026-12-24T10:00:00+06:00',
        },
        'assistant_message': {
          'id': 'a-1',
          'role': 'assistant',
          'content': 'Ready',
          'severity': 'yellow',
          'metadata': {'agent': 'doctor'},
          'created_at': '2026-12-24T10:00:01+06:00',
        },
        'severity': 'yellow',
        'suggest_doctor': true,
        'doctor_suggestions': [
          {
            'id': 'dr-1',
            'name': 'Dr. Nasrin',
            'specialty': 'Diabetes & Endocrinology',
            'specialty_id': 'diabetes_endocrinology',
            'area': 'Dhanmondi',
            'city': 'Dhaka',
            'fee': '800 BDT',
            'reason': 'Matches your recorded diabetes',
          },
        ],
        'action': {
          'type': 'open_summary_pdf',
          'days': 30,
          'note': 'Sugar rising after lunch',
        },
      });

      expect(res.doctorSuggestions.length, 1);
      expect(
        res.doctorSuggestions.first.reason,
        'Matches your recorded diabetes',
      );
      expect(
        res.assistantMessage.doctorSuggestions.first.id,
        'dr-1',
      );
      expect(res.action?.isOpenSummaryPdf, isTrue);
      expect(res.action?.days, 30);
      expect(res.action?.note, 'Sugar rising after lunch');
      expect(res.assistantMessage.chatAction?.days, 30);
    });

    test('parses summary_last_viewed_at on AppointmentModel', () {
      final appt = AppointmentModel.fromJson({
        'id': 'appt-1',
        'doctor_id': 'dr-1',
        'doctor_name': 'Dr. Nasrin',
        'status': 'confirmed',
        'preferred_date': '2026-12-25',
        'reason': 'Follow-up',
        'allow_summary': true,
        'summary_last_viewed_at': '2026-12-24T14:35:00+06:00',
        'created_at': '2026-12-24T10:00:00+06:00',
        'updated_at': '2026-12-24T10:00:00+06:00',
      });
      expect(appt.summaryLastViewedAt, '2026-12-24T14:35:00+06:00');
    });
  });
}
