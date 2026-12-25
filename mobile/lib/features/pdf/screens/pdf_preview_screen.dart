import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';
import 'package:sheba_bondhu/features/pdf/providers/pdf_provider.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

class PdfPreviewScreen extends ConsumerStatefulWidget {
  final SummaryPdfDocument document;
  final String? title;

  const PdfPreviewScreen({
    super.key,
    required this.document,
    this.title,
  });

  @override
  ConsumerState<PdfPreviewScreen> createState() => _PdfPreviewScreenState();
}

class _PdfPreviewScreenState extends ConsumerState<PdfPreviewScreen> {
  bool _sharing = false;
  bool _printing = false;

  Future<void> _handleShare(AppLocalizations l10n) async {
    if (_sharing || _printing) return;
    setState(() => _sharing = true);
    try {
      await ref
          .read(pdfActionsProvider)
          .sharePdf(widget.document.bytes, widget.document.filename);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pdfActionError)),
      );
    } finally {
      if (mounted) {
        setState(() => _sharing = false);
      }
    }
  }

  Future<void> _handlePrint(AppLocalizations l10n) async {
    if (_sharing || _printing) return;
    setState(() => _printing = true);
    try {
      await ref
          .read(pdfActionsProvider)
          .printPdf(widget.document.bytes, widget.document.filename);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.pdfActionError)),
      );
    } finally {
      if (mounted) {
        setState(() => _printing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final colorScheme = Theme.of(context).colorScheme;
    final previewBuilder = ref.watch(pdfPreviewBuilderProvider);
    final isBusy = _sharing || _printing;

    return Scaffold(
      appBar: AppTopBar(
        title: widget.title ?? l10n.pdfPreviewTitle,
        showProfileButton: false,
      ),
      body: Column(
        children: [
          Expanded(
            child: previewBuilder(context, widget.document),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colorScheme.surface,
              border: Border(
                top: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: OutlinedButton.icon(
                          key: const Key('pdf_preview_print_button'),
                          onPressed: isBusy ? null : () => _handlePrint(l10n),
                          icon: _printing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.print_outlined),
                          label: Text(l10n.pdfPrintButton),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: FilledButton.icon(
                          key: const Key('pdf_preview_share_button'),
                          onPressed: isBusy ? null : () => _handleShare(l10n),
                          icon: _sharing
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.share_outlined),
                          label: Text(l10n.pdfShareButton),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
