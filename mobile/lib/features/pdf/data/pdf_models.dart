import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';

const List<int> kSummaryPdfAllowedDays = <int>[7, 14, 30];
const int kDefaultSummaryPdfDays = 14;
const int kMaxSummaryPdfNoteLength = 500;

class SummaryPdfDocument {
  final Uint8List bytes;
  final String filename;

  const SummaryPdfDocument({
    required this.bytes,
    required this.filename,
  });
}

enum SummarySheetValidationError {
  invalidDays,
  noteTooLong,
}

int normalizeSummaryDays(int? rawDays) {
  if (rawDays != null && kSummaryPdfAllowedDays.contains(rawDays)) {
    return rawDays;
  }
  return kDefaultSummaryPdfDays;
}

List<SummarySheetValidationError> validateDoctorSummarySheet({
  required int days,
  required String note,
}) {
  final errors = <SummarySheetValidationError>[];
  if (!kSummaryPdfAllowedDays.contains(days)) {
    errors.add(SummarySheetValidationError.invalidDays);
  }
  if (note.trim().length > kMaxSummaryPdfNoteLength) {
    errors.add(SummarySheetValidationError.noteTooLong);
  }
  return errors;
}

String extractPdfFilenameFromDisposition(
  String? contentDisposition, {
  DateTime? now,
}) {
  if (contentDisposition != null && contentDisposition.trim().isNotEmpty) {
    final quotedMatch = RegExp(
      r'filename\s*=\s*"([^"]+)"',
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    final unquotedMatch = quotedMatch ??
        RegExp(
          r'filename\s*=\s*([^;\s]+)',
          caseSensitive: false,
        ).firstMatch(contentDisposition);
    final candidate = unquotedMatch?.group(1)?.trim();
    if (candidate != null &&
        candidate.isNotEmpty &&
        !candidate.contains('/') &&
        !candidate.contains('\\') &&
        !candidate.contains('..') &&
        candidate.toLowerCase().endsWith('.pdf')) {
      return candidate;
    }
  }

  final effectiveNow = now ?? DateTime.now().toUtc().add(const Duration(hours: 6));
  final yyyy = effectiveNow.year.toString().padLeft(4, '0');
  final mm = effectiveNow.month.toString().padLeft(2, '0');
  final dd = effectiveNow.day.toString().padLeft(2, '0');
  return 'ShebaBondhu_Summary_$yyyy-$mm-$dd.pdf';
}

String mapPdfError(Object error, AppLocalizations l10n) {
  final ApiException? apiErr;
  if (error is ApiException) {
    apiErr = error;
  } else if (error is DioException) {
    apiErr = ApiException.fromDioException(error);
  } else {
    return l10n.pdfErrorNetwork;
  }

  final code = apiErr.code.trim().toUpperCase();
  final status = apiErr.statusCode;

  switch (code) {
    case 'SUMMARY_NOT_ALLOWED':
      return l10n.pdfErrorSummaryNotAllowed;
    case 'DOCTOR_NOT_VERIFIED':
      return l10n.pdfErrorDoctorNotVerified;
    case 'APPOINTMENT_NOT_CONFIRMED':
      return l10n.pdfErrorAppointmentNotConfirmed;
    case 'FORBIDDEN':
      return l10n.pdfErrorForbidden;
    case 'RATE_LIMITED':
      return l10n.pdfErrorRateLimited;
    case 'PDF_BUSY':
      return l10n.pdfErrorBusy;
    case 'PDF_FAILED':
      return l10n.pdfErrorFailed;
    case 'NETWORK_ERROR':
      return l10n.pdfErrorNetwork;
  }

  if (status == 403) {
    return l10n.pdfErrorForbidden;
  }
  if (status == 429) {
    return l10n.pdfErrorRateLimited;
  }
  if (status == 503) {
    return l10n.pdfErrorBusy;
  }
  if (status == null) {
    return l10n.pdfErrorNetwork;
  }

  return l10n.pdfErrorGeneric;
}
