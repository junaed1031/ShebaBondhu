import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/features/pdf/data/pdf_models.dart';
import 'package:sheba_bondhu/features/pdf/providers/pdf_provider.dart';
import 'package:sheba_bondhu/features/pdf/screens/pdf_preview_screen.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';

Future<void> showDoctorSummarySheet(
  BuildContext context, {
  int initialDays = kDefaultSummaryPdfDays,
  String? initialNote,
}) {
  final parentNavigator = Navigator.of(context, rootNavigator: false);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DoctorSummarySheet(
      initialDays: initialDays,
      initialNote: initialNote,
      parentNavigator: parentNavigator,
    ),
  );
}

class DoctorSummarySheet extends ConsumerStatefulWidget {
  final int initialDays;
  final String? initialNote;
  final NavigatorState? parentNavigator;

  const DoctorSummarySheet({
    super.key,
    this.initialDays = kDefaultSummaryPdfDays,
    this.initialNote,
    this.parentNavigator,
  });

  @override
  ConsumerState<DoctorSummarySheet> createState() => _DoctorSummarySheetState();
}

class _DoctorSummarySheetState extends ConsumerState<DoctorSummarySheet> {
  late int _selectedDays;
  late final TextEditingController _noteController;
  bool _submitting = false;
  bool _showValidationError = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedDays = normalizeSummaryDays(widget.initialDays);
    _noteController = TextEditingController(text: widget.initialNote ?? '');
    _noteController.addListener(_onNoteChanged);
  }

  @override
  void dispose() {
    _noteController.removeListener(_onNoteChanged);
    _noteController.dispose();
    super.dispose();
  }

  void _onNoteChanged() {
    if (!mounted) return;
    setState(() {
      if (_errorMessage != null) {
        _errorMessage = null;
      }
    });
  }

  Future<void> _createPdf(AppLocalizations l10n) async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final errors = validateDoctorSummarySheet(
      days: _selectedDays,
      note: _noteController.text,
    );
    if (errors.isNotEmpty) {
      setState(() {
        _showValidationError = true;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final appLang = l10n.localeName.toLowerCase().startsWith('bn') ? 'bn' : 'en';
    final trimmedNote = _noteController.text.trim();
    final navigator = widget.parentNavigator ?? Navigator.of(context);
    final sheetNavigator = Navigator.of(context);

    try {
      final doc = await ref.read(pdfRepositoryProvider).generateDoctorSummary(
            language: appLang,
            days: _selectedDays,
            note: trimmedNote.isEmpty ? null : trimmedNote,
          );
      if (!mounted) return;

      if (widget.parentNavigator != null && sheetNavigator.canPop()) {
        sheetNavigator.pop();
      }
      await navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PdfPreviewScreen(
            document: doc,
            title: l10n.pdfPreviewTitle,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = mapPdfError(error, l10n);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final appColors = context.appColors;

    final isBn = locale.toLowerCase().startsWith('bn');
    final languageName =
        isBn ? l10n.doctorSummaryLanguageBn : l10n.doctorSummaryLanguageEn;

    final trimmedNoteLength = _noteController.text.trim().length;
    final noteTooLong = trimmedNoteLength > kMaxSummaryPdfNoteLength;
    final validationErrors = _showValidationError
        ? validateDoctorSummarySheet(
            days: _selectedDays,
            note: _noteController.text,
          )
        : const <SummarySheetValidationError>[];
    final noteError =
        (noteTooLong && _showValidationError) ||
                validationErrors.contains(SummarySheetValidationError.noteTooLong)
            ? l10n.doctorSummaryNoteTooLongError(
                localizeDigits('$kMaxSummaryPdfNoteLength', locale),
              )
            : null;

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      key: const Key('doctor_summary_sheet'),
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xl + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.doctorSummarySheetTitle,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Period selector (7 / 14 / 30 days, default 14)
          Text(
            l10n.doctorSummaryPeriodLabel,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: kSummaryPdfAllowedDays.map((days) {
              final label = l10n.doctorSummaryPeriodDays(
                localizeDigits('$days', locale),
              );
              return ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ChoiceChip(
                  key: Key('summary_period_chip_$days'),
                  label: Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  selected: _selectedDays == days,
                  onSelected: _submitting
                      ? null
                      : (selected) {
                          if (selected) {
                            setState(() {
                              _selectedDays = days;
                              _errorMessage = null;
                            });
                          }
                        },
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Language follows app language
          Row(
            children: [
              Icon(
                Icons.language_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.doctorSummaryLanguageLabel(languageName),
                  key: const Key('summary_language_label'),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),

          // Optional note (max 500 chars with counter)
          Text(
            l10n.doctorSummaryNoteLabel,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('summary_note_field'),
            controller: _noteController,
            enabled: !_submitting,
            minLines: 3,
            maxLines: 4,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: l10n.doctorSummaryNoteHint,
              errorText: noteError,
              counter: Text(
                l10n.doctorSummaryNoteCounter(
                  localizeDigits('$trimmedNoteLength', locale),
                  localizeDigits('$kMaxSummaryPdfNoteLength', locale),
                ),
                key: const Key('summary_note_counter'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: noteTooLong
                      ? colorScheme.error
                      : colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Short privacy notice
          Container(
            key: const Key('summary_privacy_notice'),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: appColors.infoContainer,
              borderRadius: AppRadius.buttonBorder,
              border: Border.all(
                color: appColors.info.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.privacy_tip_outlined,
                  size: 20,
                  color: appColors.onInfoContainer,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.doctorSummaryPrivacyNotice,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: appColors.onInfoContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (_errorMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              key: const Key('summary_sheet_error_banner'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: AppRadius.buttonBorder,
                border: Border.all(color: colorScheme.error),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AppSpacing.xl),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              key: const Key('summary_create_pdf_button'),
              onPressed: _submitting ? null : () => _createPdf(l10n),
              icon: _submitting
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined),
              label: Text(
                _submitting
                    ? l10n.doctorSummaryCreatingPdf
                    : l10n.doctorSummaryCreatePdfButton,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
