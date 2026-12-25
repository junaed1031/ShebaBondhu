import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';

class PdfRepository {
  final ApiClient apiClient;

  PdfRepository({required this.apiClient});

  /// Requests POST /pdf/doctor-summary and returns the PDF bytes in memory.
  /// Never logs request bodies, notes, or PDF contents, and never writes to public storage.
  Future<SummaryPdfDocument> generateDoctorSummary({
    required String language,
    int days = kDefaultSummaryPdfDays,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final response = await apiClient.post<List<int>>(
      '/pdf/doctor-summary',
      data: <String, dynamic>{
        'language': language,
        'days': days,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 30),
        headers: const <String, dynamic>{
          'Accept': 'application/pdf',
        },
      ),
    );

    final rawBytes = response.data;
    if (rawBytes == null || rawBytes.isEmpty) {
      throw const ApiException(
        code: 'PDF_FAILED',
        message: 'Empty PDF response',
        statusCode: 503,
      );
    }

    final filename = extractPdfFilenameFromDisposition(
      response.headers.value('content-disposition'),
    );
    return SummaryPdfDocument(
      bytes: Uint8List.fromList(rawBytes),
      filename: filename,
    );
  }

  /// Requests GET /appointments/{id}/summary.pdf and returns the PDF bytes in memory.
  /// Never logs PDF contents, and never writes to public storage.
  Future<SummaryPdfDocument> getAppointmentSummaryPdf(
    String appointmentId, {
    String? language,
    int days = kDefaultSummaryPdfDays,
  }) async {
    final cleanedLang = language?.trim();
    final response = await apiClient.get<List<int>>(
      '/appointments/${appointmentId.trim()}/summary.pdf',
      queryParameters: <String, dynamic>{
        'days': days,
        if (cleanedLang != null && cleanedLang.isNotEmpty)
          'language': cleanedLang,
      },
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(seconds: 30),
        headers: const <String, dynamic>{
          'Accept': 'application/pdf',
        },
      ),
    );

    final rawBytes = response.data;
    if (rawBytes == null || rawBytes.isEmpty) {
      throw const ApiException(
        code: 'PDF_FAILED',
        message: 'Empty PDF response',
        statusCode: 503,
      );
    }

    final filename = extractPdfFilenameFromDisposition(
      response.headers.value('content-disposition'),
    );
    return SummaryPdfDocument(
      bytes: Uint8List.fromList(rawBytes),
      filename: filename,
    );
  }
}
