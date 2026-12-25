import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:sheba_bondhu/core/network/api_client.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_repository.dart';

final pdfRepositoryProvider = Provider<PdfRepository>((ref) {
  return PdfRepository(apiClient: ref.watch(apiClientProvider));
});

abstract class PdfActionsDelegate {
  Future<bool> sharePdf(Uint8List bytes, String filename);
  Future<bool> printPdf(Uint8List bytes, String filename);
}

class PrintingPdfActionsDelegate implements PdfActionsDelegate {
  const PrintingPdfActionsDelegate();

  @override
  Future<bool> sharePdf(Uint8List bytes, String filename) {
    // printing writes temporarily to the app cache dir (/share) via FileProvider
    // with deleteOnExit() on Android; never writes to public storage.
    return Printing.sharePdf(
      bytes: bytes,
      filename: filename,
    );
  }

  @override
  Future<bool> printPdf(Uint8List bytes, String filename) {
    return Printing.layoutPdf(
      name: filename,
      onLayout: (_) async => bytes,
    );
  }
}

final pdfActionsProvider = Provider<PdfActionsDelegate>((ref) {
  return const PrintingPdfActionsDelegate();
});

typedef PdfPreviewWidgetBuilder = Widget Function(
  BuildContext context,
  SummaryPdfDocument document,
);

Widget defaultPdfPreviewBuilder(
  BuildContext context,
  SummaryPdfDocument document,
) {
  return PdfPreview(
    build: (_) async => document.bytes,
    pdfFileName: document.filename,
    allowPrinting: false,
    allowSharing: false,
    canChangePageFormat: false,
    canChangeOrientation: false,
    canDebug: false,
    useActions: false,
  );
}

final pdfPreviewBuilderProvider = Provider<PdfPreviewWidgetBuilder>((ref) {
  return defaultPdfPreviewBuilder;
});
