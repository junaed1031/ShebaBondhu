import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/time_format.dart';
import 'package:sheba_bondhu/features/doctor/data/appointment_formatters.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_models.dart';
import 'package:sheba_bondhu/features/doctor/data/prescription_repository.dart';
import 'package:sheba_bondhu/features/doctor/providers/prescription_provider.dart';
import 'package:sheba_bondhu/features/doctor/widgets/prescription_status_chip.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_card.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/primary_button.dart';
import 'package:sheba_bondhu/shared/widgets/section_header.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';

class PrescriptionReviewScreen extends ConsumerStatefulWidget {
  final String prescriptionId;

  const PrescriptionReviewScreen({
    super.key,
    required this.prescriptionId,
  });

  @override
  ConsumerState<PrescriptionReviewScreen> createState() =>
      _PrescriptionReviewScreenState();
}

class _PrescriptionReviewScreenState
    extends ConsumerState<PrescriptionReviewScreen> {
  final Set<String> _selectedIds = <String>{};
  String? _initializedForRxId;
  bool _submitting = false;
  PrescriptionConfirmResultModel? _confirmResult;

  bool _isNotFoundError(Object error) {
    if (error is ApiException) {
      return error.statusCode == 404 || error.code == 'NOT_FOUND';
    }
    return false;
  }

  void _syncInitialSelection(PrescriptionModel rx) {
    if (_initializedForRxId == rx.id) return;
    _initializedForRxId = rx.id;
    _selectedIds
      ..clear()
      ..addAll(rx.items.map((it) => it.id).where((id) => id.isNotEmpty));
  }

  void _refreshMedicineAndReminders() {
    ref.invalidate(medicineListProvider);
    ref.invalidate(todayDosesProvider);
    ref.invalidate(weeklyAdherenceProvider);
    unawaited(
      ref.read(medicineListProvider.notifier).refresh().catchError((_) {}),
    );
    unawaited(
      ref.read(todayDosesProvider.notifier).refresh().catchError((_) {}),
    );
    ref.invalidate(prescriptionListProvider);
    ref.invalidate(prescriptionDetailProvider(widget.prescriptionId));
  }

  Future<void> _confirm(
    PrescriptionModel rx, {
    required bool allItems,
    required AppLocalizations l10n,
  }) async {
    if (_submitting || !rx.isSent) return;
    final selected = allItems
        ? null
        : rx.items
            .map((it) => it.id)
            .where((id) => _selectedIds.contains(id))
            .toList();
    if (selected != null && selected.isEmpty) return;

    setState(() {
      _submitting = true;
    });

    try {
      final result = await ref
          .read(prescriptionRepositoryProvider)
          .confirmPrescription(
            rx.id,
            selectedItemIds: selected,
          );
      if (!mounted) return;
      setState(() {
        _confirmResult = result;
        _submitting = false;
      });
      _refreshMedicineAndReminders();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.prescriptionActionError)),
      );
    }
  }

  Future<void> _decline(
    PrescriptionModel rx,
    AppLocalizations l10n,
  ) async {
    if (_submitting || !rx.isSent) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.prescriptionDeclineDialogTitle),
        content: Text(l10n.prescriptionDeclineDialogMessage),
        actions: [
          TextButton(
            key: const Key('prescription_decline_dialog_cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.actionCancelButton),
          ),
          FilledButton(
            key: const Key('prescription_decline_dialog_confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.prescriptionDeclineConfirmButton),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _submitting = true;
    });
    try {
      await ref.read(prescriptionRepositoryProvider).declinePrescription(rx.id);
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      ref.invalidate(prescriptionListProvider);
      ref.invalidate(prescriptionDetailProvider(widget.prescriptionId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.prescriptionDeclineSuccess)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.prescriptionActionError)),
      );
    }
  }

  String _formatItemSchedule(
    PrescriptionItemModel item,
    String locale,
  ) {
    final times = item.effectiveTimes
        .map((t) {
          if (RegExp(r'^\d{1,2}:\d{2}$').hasMatch(t)) {
            return formatStorageTime(t, locale: locale);
          }
          return t;
        })
        .toList();
    final freqNote = item.rawFrequencyText;
    if (times.isNotEmpty && freqNote != null && freqNote.isNotEmpty) {
      return '${times.join(', ')} ($freqNote)';
    }
    if (times.isNotEmpty) {
      return times.join(', ');
    }
    return freqNote ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final l10n =
        AppLocalizations.of(context) ?? lookupAppLocalizations(const Locale('bn'));
    final locale = l10n.localeName;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final colors = context.appColors;
    final rxAsync = ref.watch(prescriptionDetailProvider(widget.prescriptionId));

    return Scaffold(
      appBar: AppTopBar(
        title: l10n.prescriptionReviewTitle,
        showProfileButton: false,
      ),
      body: SafeArea(
        child: rxAsync.when(
          loading: () => LoadingView(
            key: const Key('prescription_review_loading'),
            message: l10n.prescriptionReviewLoading,
          ),
          error: (error, _) => ErrorStateView(
            key: const Key('prescription_review_error'),
            message: _isNotFoundError(error)
                ? l10n.prescriptionReviewNotFound
                : l10n.prescriptionReviewLoadError,
            retryLabel: l10n.retry,
            retryButtonKey: const Key('prescription_review_retry_button'),
            onRetry: () => ref.invalidate(
              prescriptionDetailProvider(widget.prescriptionId),
            ),
          ),
          data: (rx) {
            _syncInitialSelection(rx);
            final effectiveResult = _confirmResult ?? rx.confirmResult;
            final dateLabel = formatAppointmentDate(
              rx.appointmentDate,
              locale: locale,
            );
            final interactionAdvice = (rx.interactionAdvice != null &&
                    rx.interactionAdvice!.trim().isNotEmpty)
                ? rx.interactionAdvice!.trim()
                : l10n.prescriptionInteractionAdviceFallback;
            final disclaimerText = rx.disclaimer.trim().isNotEmpty
                ? rx.disclaimer.trim()
                : l10n.prescriptionDisclaimerFallback;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header: doctor name & date
                      AppCard(
                        key: const Key('prescription_header_card'),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rx.doctorName,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    '${l10n.prescriptionAppointmentDateLabel}: $dateLabel',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            PrescriptionStatusChip(
                              status: effectiveResult != null
                                  ? 'confirmed'
                                  : rx.status,
                            ),
                          ],
                        ),
                      ),

                      if (effectiveResult != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        _ConfirmResultCard(
                          result: effectiveResult,
                          l10n: l10n,
                          locale: locale,
                        ),
                      ],

                      if (rx.doctorNote != null) ...[
                        const SizedBox(height: AppSpacing.lg),
                        SectionHeader(
                          title: l10n.prescriptionDoctorNoteTitle,
                          icon: Icons.note_alt_outlined,
                        ),
                        AppCard(
                          key: const Key('prescription_doctor_note_card'),
                          child: Text(
                            rx.doctorNote!,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                      ],

                      const SizedBox(height: AppSpacing.lg),
                      SectionHeader(
                        title: l10n.prescriptionMedicinesSectionTitle,
                        icon: Icons.medication_outlined,
                      ),
                      AppCard(
                        key: const Key('prescription_items_card'),
                        child: Column(
                          children: [
                            for (var i = 0; i < rx.items.length; i++) ...[
                              _PrescriptionItemRow(
                                item: rx.items[i],
                                scheduleText:
                                    _formatItemSchedule(rx.items[i], locale),
                                showCheckbox:
                                    rx.isSent && effectiveResult == null,
                                selected: _selectedIds.contains(rx.items[i].id),
                                enabled: !_submitting,
                                l10n: l10n,
                                locale: locale,
                                onChanged: (checked) {
                                  setState(() {
                                    if (checked == true) {
                                      _selectedIds.add(rx.items[i].id);
                                    } else {
                                      _selectedIds.remove(rx.items[i].id);
                                    }
                                  });
                                },
                              ),
                              if (i < rx.items.length - 1)
                                const Divider(height: AppSpacing.lg),
                            ],
                          ],
                        ),
                      ),

                      // Neutral info-style interaction notes + fixed advice
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        key: const Key('prescription_interaction_notes_card'),
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          color: colors.infoContainer,
                          borderRadius: AppRadius.cardBorder,
                          border: Border.all(
                            color: colors.info.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  color: colors.onInfoContainer,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    l10n.prescriptionInteractionTitle,
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      color: colors.onInfoContainer,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (rx.interactionNotes.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.md),
                              for (var i = 0;
                                  i < rx.interactionNotes.length;
                                  i++) ...[
                                if (i > 0) const SizedBox(height: AppSpacing.sm),
                                Text(
                                  '• ${l10n.prescriptionInteractionPair(rx.interactionNotes[i].medicineName, rx.interactionNotes[i].activeMedicineName)}: ${rx.interactionNotes[i].note}',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.onInfoContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              interactionAdvice,
                              key: const Key('prescription_interaction_advice'),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onInfoContainer,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Fixed disclaimer line
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        key: const Key('prescription_disclaimer_card'),
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: AppRadius.buttonBorder,
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: Text(
                          disclaimerText,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ),

                      if (rx.isSent && effectiveResult == null) ...[
                        const SizedBox(height: AppSpacing.xl),
                        PrimaryButton(
                          buttonKey: const Key('prescription_add_all_button'),
                          label: l10n.prescriptionAddAllButton,
                          icon: Icons.playlist_add_check_rounded,
                          isLoading: _submitting,
                          onPressed: _submitting
                              ? null
                              : () => _confirm(
                                    rx,
                                    allItems: true,
                                    l10n: l10n,
                                  ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            key: const Key('prescription_add_selected_button'),
                            onPressed: (!_submitting && _selectedIds.isNotEmpty)
                                ? () => _confirm(
                                      rx,
                                      allItems: false,
                                      l10n: l10n,
                                    )
                                : null,
                            icon: const Icon(Icons.check_box_outlined),
                            label: Text(
                              l10n.prescriptionAddSelectedButton(
                                localizeDigits('${_selectedIds.length}', locale),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        SizedBox(
                          height: 48,
                          child: TextButton.icon(
                            key: const Key('prescription_decline_button'),
                            style: TextButton.styleFrom(
                              foregroundColor: colorScheme.error,
                            ),
                            onPressed: _submitting
                                ? null
                                : () => _decline(rx, l10n),
                            icon: const Icon(Icons.close_rounded),
                            label: Text(l10n.prescriptionDeclineButton),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PrescriptionItemRow extends StatelessWidget {
  final PrescriptionItemModel item;
  final String scheduleText;
  final bool showCheckbox;
  final bool selected;
  final bool enabled;
  final AppLocalizations l10n;
  final String locale;
  final ValueChanged<bool?> onChanged;

  const _PrescriptionItemRow({
    required this.item,
    required this.scheduleText,
    required this.showCheckbox,
    required this.selected,
    required this.enabled,
    required this.l10n,
    required this.locale,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final titleParts = <String>[
      item.medicineName,
      if (item.doseText != null && item.doseText!.isNotEmpty) item.doseText!,
    ];

    String? durationLabel;
    if (item.durationDays != null) {
      durationLabel = l10n.prescriptionDurationDays(
        localizeDigits('${item.durationDays}', locale),
      );
    } else if (item.endDate != null) {
      durationLabel = l10n.prescriptionEndDateLabel(
        formatAppointmentDate(item.endDate!, locale: locale),
      );
    }

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titleParts.join(' • '),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        if (scheduleText.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            scheduleText,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (item.instructions != null && item.instructions!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.instructions!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (durationLabel != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            durationLabel,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (!showCheckbox) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: details,
      );
    }

    return InkWell(
      onTap: enabled ? () => onChanged(!selected) : null,
      borderRadius: AppRadius.buttonBorder,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                key: Key('prescription_item_checkbox_${item.id}'),
                value: selected,
                onChanged: enabled ? onChanged : null,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: details),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConfirmResultCard extends StatelessWidget {
  final PrescriptionConfirmResultModel result;
  final AppLocalizations l10n;
  final String locale;

  const _ConfirmResultCard({
    required this.result,
    required this.l10n,
    required this.locale,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;

    return Container(
      key: const Key('prescription_confirm_result_card'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.successContainer,
        borderRadius: AppRadius.cardBorder,
        border: Border.all(color: colors.success.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                color: colors.onSuccessContainer,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.prescriptionResultTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.onSuccessContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.prescriptionResultAddedCount(
              localizeDigits('${result.added.length}', locale),
            ),
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSuccessContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final item in result.added)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '• ${item.medicineName}${item.dose.isNotEmpty ? ' (${item.dose})' : ''}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSuccessContainer,
                ),
              ),
            ),
          if (result.skipped.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              l10n.prescriptionResultSkippedCount(
                localizeDigits('${result.skipped.length}', locale),
              ),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSuccessContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final skipped in result.skipped)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  '• ${skipped.medicineName}: ${skipped.reason}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSuccessContainer,
                  ),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.prescriptionResultRemindersUpdated,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSuccessContainer,
            ),
          ),
        ],
      ),
    );
  }
}
