import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/theme/app_theme.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/data/action_card_prefill.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_input_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_settings_provider.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_sessions_screen.dart';
import 'package:sheba_bondhu/features/chat/widgets/action_confirmation_card.dart';
import 'package:sheba_bondhu/features/chat/widgets/chat_doctor_cards.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/chat/widgets/message_bubble.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/chat/widgets/voice_input_button.dart';
import 'package:sheba_bondhu/features/doctor/screens/appointment_request_screen.dart';
import 'package:sheba_bondhu/features/doctor/screens/doctor_profile_screen.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_models.dart';
import 'package:sheba_bondhu/features/medicine/data/medicine_repository.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/medicine/screens/add_medicine_screen.dart';
import 'package:sheba_bondhu/features/medicine/screens/medicine_list_screen.dart';
import 'package:sheba_bondhu/features/pdf/widgets/doctor_summary_sheet.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/features/readings/screens/add_reading_screen.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';
import 'package:sheba_bondhu/shared/widgets/state_views.dart';
import 'package:sheba_bondhu/shared/widgets/status_chip.dart';

class ChatScreen extends ConsumerStatefulWidget {
  final EmergencyUrlLauncher? urlLauncher;

  const ChatScreen({
    super.key,
    this.urlLauncher,
  });

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();
  String _voiceBaseText = '';
  bool _applyingVoiceText = false;
  double _lastViewInsetsBottom = 0;
  Timer? _autoSendTimer;
  int? _autoSendSecondsLeft;

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
    _scrollToBottom(animated: false);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    if (bottomInset > _lastViewInsetsBottom && _scrollController.hasClients) {
      _scrollToBottom(animated: true);
    }
    _lastViewInsetsBottom = bottomInset;
  }

  @override
  void dispose() {
    _autoSendTimer?.cancel();
    _autoSendTimer = null;
    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _scrollController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    if (!_applyingVoiceText && _autoSendSecondsLeft != null) {
      _cancelAutoSendCountdown(updateState: false);
    }
    if (!_applyingVoiceText && ref.read(voiceInputProvider).isListening) {
      _voiceBaseText = _inputController.text;
    }
    setState(() {});
  }

  void _cancelAutoSendCountdown({bool updateState = true}) {
    _autoSendTimer?.cancel();
    _autoSendTimer = null;
    if (_autoSendSecondsLeft != null) {
      if (updateState && mounted) {
        setState(() {
          _autoSendSecondsLeft = null;
        });
      } else {
        _autoSendSecondsLeft = null;
      }
    }
  }

  void _startAutoSendCountdown() {
    if (!mounted) return;
    if (!ref.read(voiceAutoSendProvider)) return;
    final chatState = ref.read(chatProvider).value;
    final now = ref.read(chatClockProvider)();
    final text = _inputController.text.trim();
    if (chatState == null ||
        chatState.isSending ||
        chatState.isRateLimitedAt(now) ||
        text.isEmpty ||
        _inputController.text.characters.length > kMaxChatMessageLength) {
      return;
    }

    _autoSendTimer?.cancel();
    setState(() {
      _autoSendSecondsLeft = 3;
    });
    _autoSendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final currentLeft = _autoSendSecondsLeft;
      if (currentLeft == null) {
        timer.cancel();
        return;
      }
      if (currentLeft <= 1) {
        timer.cancel();
        _autoSendTimer = null;
        setState(() {
          _autoSendSecondsLeft = null;
        });
        unawaited(_handleSend());
      } else {
        setState(() {
          _autoSendSecondsLeft = currentLeft - 1;
        });
      }
    });
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (animated) {
        _scrollController.animateTo(
          maxExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      } else {
        _scrollController.jumpTo(maxExtent);
      }
    });
  }

  void _fillExamplePrompt(String prompt) {
    final clamped = prompt.characters.length > kMaxChatMessageLength
        ? prompt.characters.take(kMaxChatMessageLength).toString()
        : prompt;
    _inputController.value = TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
    );
    _inputFocusNode.requestFocus();
  }

  void _applyRecognizedWords(String recognizedWords) {
    if (!mounted) return;
    final String combined;
    if (_voiceBaseText.isEmpty) {
      combined = recognizedWords;
    } else if (recognizedWords.isEmpty) {
      combined = _voiceBaseText;
    } else if (RegExp(r'\s$').hasMatch(_voiceBaseText)) {
      combined = '$_voiceBaseText$recognizedWords';
    } else {
      combined = '$_voiceBaseText $recognizedWords';
    }

    final clamped = combined.characters.length > kMaxChatMessageLength
        ? combined.characters.take(kMaxChatMessageLength).toString()
        : combined;

    _applyingVoiceText = true;
    _inputController.value = TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
    );
    _applyingVoiceText = false;
  }

  Future<void> _handleVoiceToggle(String appLanguage) async {
    _cancelAutoSendCountdown();
    final voiceState = ref.read(voiceInputProvider);
    if (!voiceState.isListening) {
      _voiceBaseText = _inputController.text;
    }
    await ref.read(voiceInputProvider.notifier).toggleListening(
          appLanguage: appLanguage,
          onWords: _applyRecognizedWords,
          onFallbackToTyping: () {
            if (mounted) {
              _inputFocusNode.requestFocus();
            }
          },
          onFinished: _startAutoSendCountdown,
        );
  }

  Future<void> _sendMessageText(
    String rawText, {
    bool clearInputOnSuccess = false,
  }) async {
    _cancelAutoSendCountdown();
    final chatState = ref.read(chatProvider).value;
    final now = ref.read(chatClockProvider)();
    if (chatState == null ||
        chatState.isSending ||
        chatState.isRateLimitedAt(now) ||
        rawText.trim().isEmpty ||
        rawText.characters.length > kMaxChatMessageLength) {
      return;
    }

    final voiceNotifier = ref.read(voiceInputProvider.notifier);
    if (ref.read(voiceInputProvider).isListening) {
      await voiceNotifier.stopListening();
      if (!mounted) return;
    }
    voiceNotifier.dismissFeedback();

    final locationService = ref.read(locationPermissionServiceProvider);
    final location = await locationService.resolveLocationForRequest(
      onShowExplanation: () => showLocationExplanationDialog(context),
    );
    if (!mounted) return;

    final sent = await ref
        .read(chatProvider.notifier)
        .sendMessage(rawText, location: location);
    if (!mounted) return;
    if (sent && clearInputOnSuccess) {
      _inputController.clear();
    }
  }

  Future<void> _handleSend() async {
    await _sendMessageText(
      _inputController.text,
      clearInputOnSuccess: true,
    );
  }

  Future<void> _openEditForAction(PendingActionModel action) async {
    _cancelAutoSendCountdown();
    void onSaved() {
      unawaited(
        ref.read(chatProvider.notifier).cancelPendingActionAfterEdit(action.id),
      );
    }

    if (action.tool == 'add_medicine') {
      final prefill = parseMedicinePrefillFromCard(action);
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        await router.push(
          '/medicine/add',
          extra: AddMedicineRouteArgs(prefill: prefill, onSaved: onSaved),
        );
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AddMedicineScreen(
              prefill: prefill,
              onSaved: onSaved,
            ),
          ),
        );
      }
      return;
    }

    if (action.tool == 'update_medicine') {
      final prefill = parseMedicinePrefillFromCard(action);
      List<MedicineModel> activeMeds =
          ref.read(medicineListProvider).value ?? const [];
      if (activeMeds.isEmpty) {
        try {
          activeMeds = await ref
              .read(medicineRepositoryProvider)
              .getMedicines(activeOnly: true);
        } catch (_) {
          activeMeds = const [];
        }
      }
      if (!mounted) return;
      final merged = mergeMedicineUpdatePrefill(prefill, activeMeds);
      final router = GoRouter.maybeOf(context);
      if (merged != null) {
        if (router != null) {
          await router.push(
            '/medicine/edit',
            extra: AddMedicineRouteArgs(
              medicineToEdit: merged,
              onSaved: onSaved,
            ),
          );
        } else {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AddMedicineScreen(
                medicineToEdit: merged,
                onSaved: onSaved,
              ),
            ),
          );
        }
      } else {
        if (router != null) {
          await router.push(
            '/medicine/add',
            extra: AddMedicineRouteArgs(prefill: prefill, onSaved: onSaved),
          );
        } else {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AddMedicineScreen(
                prefill: prefill,
                onSaved: onSaved,
              ),
            ),
          );
        }
      }
      return;
    }

    if (action.tool == 'record_reading') {
      final prefill = parseReadingPrefillFromCard(action);
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        await router.push(
          '/readings/add',
          extra: AddReadingRouteArgs(
            initialType: prefill.type,
            prefill: prefill,
            onSaved: onSaved,
          ),
        );
      } else {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AddReadingScreen(
              initialType: prefill.type,
              prefill: prefill,
              onSaved: onSaved,
            ),
          ),
        );
      }
    }
  }

  void _openSessions() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/chat/sessions');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const ChatSessionsScreen(),
        ),
      );
    }
  }

  void _openMedicineTab() {
    _cancelAutoSendCountdown();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/medicines');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const MedicineListScreen(),
        ),
      );
    }
  }

  void _openDoctorProfile(String doctorId) {
    _cancelAutoSendCountdown();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctors/$doctorId');
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DoctorProfileScreen(doctorId: doctorId),
        ),
      );
    }
  }

  void _openRequestAppointment(ChatDoctorResultModel doctor) {
    _cancelAutoSendCountdown();
    final publicDoctor = doctor.toPublicDoctorModel();
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/doctors/${doctor.id}/request', extra: publicDoctor);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AppointmentRequestScreen(
            doctorId: doctor.id,
            initialDoctor: publicDoctor,
          ),
        ),
      );
    }
  }

  void _openDoctorSummarySheet({int days = 14, String? note}) {
    _cancelAutoSendCountdown();
    unawaited(
      showDoctorSummarySheet(
        context,
        initialDays: days,
        initialNote: note,
      ),
    );
  }

  Future<void> _showCheckMedicineDialog(AppLocalizations l10n) async {
    _cancelAutoSendCountdown();
    final medicineName = await showDialog<String>(
      context: context,
      builder: (_) => _CheckMedicineDialog(l10n: l10n),
    );
    if (!mounted || medicineName == null || medicineName.isEmpty) return;
    await _sendMessageText(l10n.chatCheckMedicineQuery(medicineName));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolvedL10n =
        l10n ?? lookupAppLocalizations(const Locale('bn'));
    final locale = resolvedL10n.localeName;
    final chatAsync = ref.watch(chatProvider);
    final voiceState = ref.watch(voiceInputProvider);
    final now = ref.watch(chatClockProvider)();

    ref.listen<AsyncValue<ChatViewState>>(chatProvider, (prev, next) {
      final prevData = prev?.value;
      final nextData = next.value;
      if (nextData == null) return;

      if (prevData != null &&
          prevData.activeSessionId != nextData.activeSessionId) {
        _cancelAutoSendCountdown();
        if (ref.read(voiceInputProvider).isListening) {
          unawaited(ref.read(voiceInputProvider.notifier).stopListening());
        }
      }

      final nextSummaryReq = nextData.pendingSummarySheetRequest;
      if (nextSummaryReq != null &&
          nextSummaryReq != prevData?.pendingSummarySheetRequest) {
        ref.read(chatProvider.notifier).clearPendingSummarySheetRequest();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _openDoctorSummarySheet(
            days: nextSummaryReq.days,
            note: nextSummaryReq.note,
          );
        });
      }

      final loadedInitially = prevData == null && nextData.messages.isNotEmpty;
      final switchedSession = prevData != null &&
          prevData.activeSessionId != nextData.activeSessionId &&
          nextData.messages.isNotEmpty;
      final appendedMessages = prevData != null &&
          nextData.messages.length > prevData.messages.length;
      final addedPendingAction = prevData != null &&
          nextData.pendingActionsByMessageId.length >
              prevData.pendingActionsByMessageId.length;
      final startedTyping =
          prevData != null && !prevData.isSending && nextData.isSending;

      if (loadedInitially || switchedSession) {
        _scrollToBottom(animated: false);
      } else if (appendedMessages || addedPendingAction || startedTyping) {
        _scrollToBottom(animated: true);
      }
    });

    final chatState = chatAsync.value;
    final isRateLimited =
        chatState != null && chatState.isRateLimitedAt(now);
    final isSending = chatState?.isSending ?? false;
    final charCount = _inputController.text.characters.length;
    final canType = chatAsync.hasValue && !isRateLimited && !isSending;
    final canSend = canType &&
        _inputController.text.trim().isNotEmpty &&
        charCount <= kMaxChatMessageLength;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppTopBar(
        title: resolvedL10n.navShebaAi,
        actions: [
          TextButton.icon(
            key: const Key('chat_doctor_summary_action'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
            onPressed: () => _openDoctorSummarySheet(),
            icon: const Icon(Icons.description_outlined, size: 20),
            label: Text(
              resolvedL10n.doctorSummaryButton,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            key: const Key('chat_sessions_action'),
            onPressed: _openSessions,
            icon: const Icon(Icons.history_rounded),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: resolvedL10n.chatSessionsTooltip,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _DisclaimerBanner(text: resolvedL10n.chatDisclaimer),
            if (chatState?.activeEmergency != null)
              EmergencyCard(
                resolution: chatState!.activeEmergency!,
                location: chatState.lastLocation,
                resolveLocation: () => ref
                    .read(locationPermissionServiceProvider)
                    .resolveIfAlreadyGranted(),
                urlLauncher: widget.urlLauncher,
              ),
            Expanded(
              child: chatAsync.when(
                loading: () => KeyedSubtree(
                  key: const Key('chat_loading_state'),
                  child: LoadingView(message: resolvedL10n.chatLoadingMessages),
                ),
                error: (err, _) => KeyedSubtree(
                  key: const Key('chat_load_error_state'),
                  child: ErrorStateView(
                    message: resolvedL10n.chatLoadError,
                    retryLabel: resolvedL10n.retry,
                    onRetry: () =>
                        ref.read(chatProvider.notifier).retryInitialLoad(),
                    retryButtonKey: const Key('chat_load_retry_button'),
                  ),
                ),
                data: (data) {
                  if (data.messages.isEmpty && !data.isSending) {
                    return _ChatEmptyView(
                      title: resolvedL10n.chatEmptyTitle,
                      subtitle: resolvedL10n.chatEmptySubtitle,
                      promptsHeader: resolvedL10n.chatExamplePromptsHeader,
                      quickChips: [
                        _ChatQuickChipItem(
                          label: resolvedL10n.chatQuickActionAddMedicine,
                          icon: Icons.add_circle_outline_rounded,
                          onTap: () => _fillExamplePrompt(
                            resolvedL10n.chatQuickActionAddMedicineExample,
                          ),
                        ),
                        _ChatQuickChipItem(
                          label: resolvedL10n.chatQuickActionRecordSugar,
                          icon: Icons.water_drop_outlined,
                          onTap: () => _fillExamplePrompt(
                            resolvedL10n.chatQuickActionRecordSugarExample,
                          ),
                        ),
                        _ChatQuickChipItem(
                          label: resolvedL10n.chatQuickActionTookMedicine,
                          icon: Icons.check_circle_outline_rounded,
                          onTap: () => _fillExamplePrompt(
                            resolvedL10n.chatQuickActionTookMedicineExample,
                          ),
                        ),
                        _ChatQuickChipItem(
                          label: resolvedL10n.chatQuickActionTodayMedicines,
                          icon: Icons.medication_outlined,
                          onTap: () => unawaited(
                            _sendMessageText(
                              resolvedL10n.chatQuickActionTodayMedicinesQuery,
                            ),
                          ),
                        ),
                        _ChatQuickChipItem(
                          label: resolvedL10n.chatQuickActionCheckMedicine,
                          icon: Icons.search_rounded,
                          onTap: () => unawaited(
                            _showCheckMedicineDialog(resolvedL10n),
                          ),
                        ),
                      ],
                      enabled: canType,
                    );
                  }

                  final itemCount =
                      data.messages.length + (data.isSending ? 1 : 0);

                  return ListView.builder(
                    key: const Key('chat_message_list'),
                    controller: _scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      if (index >= data.messages.length) {
                        return TypingIndicatorBubble(
                          label: resolvedL10n.chatTypingIndicator,
                        );
                      }
                      final msg = data.messages[index];
                      final yellowResolution = !msg.isUser
                          ? mapSeverityToCard(
                              severity: msg.severity,
                              metadata: msg.metadata,
                            )
                          : const SeverityCardResolution.none();
                      final trackedAction =
                          data.pendingActionsByMessageId[msg.id];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MessageBubble(
                            message: msg,
                            locale: locale,
                            copiedNotice: resolvedL10n.chatMessageCopied,
                            copyTooltip: resolvedL10n.chatCopyTooltip,
                            interactionInfoLabel:
                                resolvedL10n.chatInteractionInfoLabel,
                          ),
                          if (msg.isMedicineAgent ||
                              msg.suggestsOpenMedicineTab)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.xs,
                                  bottom: AppSpacing.xs,
                                ),
                                child: Wrap(
                                  spacing: AppSpacing.sm,
                                  runSpacing: AppSpacing.xs,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (msg.isMedicineAgent)
                                      StatusChip(
                                        key: Key(
                                          'medicine_source_chip_${msg.id}',
                                        ),
                                        label: resolvedL10n.chatFromMedicineList,
                                        icon: Icons.medication_outlined,
                                        variant: StatusChipVariant.neutral,
                                      ),
                                    if (msg.suggestsOpenMedicineTab)
                                      OutlinedButton.icon(
                                        key: Key(
                                          'open_medicine_tab_button_${msg.id}',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(0, 48),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.md,
                                            vertical: AppSpacing.sm,
                                          ),
                                        ),
                                        onPressed: _openMedicineTab,
                                        icon: const Icon(
                                          Icons.medication_rounded,
                                          size: 18,
                                        ),
                                        label: Text(
                                          resolvedL10n.chatOpenMedicineTab,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          if (yellowResolution.kind == SeverityCardKind.yellow)
                            YellowDoctorCard(
                              key: Key('yellow_card_${msg.id}'),
                              suggestions: msg.doctorSuggestions,
                              locale: locale,
                              onViewProfile: (doctor) =>
                                  _openDoctorProfile(doctor.id),
                              onRequestAppointment: _openRequestAppointment,
                              onDoctorSummary: () => _openDoctorSummarySheet(),
                            )
                          else if (!msg.isUser &&
                              msg.doctorSuggestions.isNotEmpty)
                            ChatDoctorCards(
                              doctors: msg.doctorSuggestions,
                              locale: locale,
                              onViewProfile: (doctor) =>
                                  _openDoctorProfile(doctor.id),
                              onRequestAppointment: _openRequestAppointment,
                            ),
                          if (!msg.isUser && msg.doctorResults.isNotEmpty)
                            ChatDoctorCards(
                              doctors: msg.doctorResults,
                              locale: locale,
                              onViewProfile: (doctor) =>
                                  _openDoctorProfile(doctor.id),
                              onRequestAppointment: _openRequestAppointment,
                            ),
                          if (!msg.isUser &&
                              msg.chatAction?.isOpenSummaryPdf == true)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: AppSpacing.xs,
                                  bottom: AppSpacing.xs,
                                ),
                                child: OutlinedButton.icon(
                                  key: Key(
                                    'chat_open_summary_action_${msg.id}',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 48),
                                  ),
                                  onPressed: () => _openDoctorSummarySheet(
                                    days: msg.chatAction!.days,
                                    note: msg.chatAction!.note,
                                  ),
                                  icon: const Icon(
                                    Icons.description_outlined,
                                    size: 20,
                                  ),
                                  label: Text(
                                    resolvedL10n.doctorSummaryButton,
                                  ),
                                ),
                              ),
                            ),
                          if (trackedAction != null)
                            ActionConfirmationCard(
                              tracked: trackedAction,
                              locale: locale,
                              clock: ref.read(chatClockProvider),
                              onConfirm: () => ref
                                  .read(chatProvider.notifier)
                                  .confirmPendingAction(
                                    trackedAction.action.id,
                                  ),
                              onEdit: trackedAction.action.supportsEdit
                                  ? () => _openEditForAction(
                                        trackedAction.action,
                                      )
                                  : null,
                              onCancel: () => ref
                                  .read(chatProvider.notifier)
                                  .cancelPendingAction(
                                    trackedAction.action.id,
                                  ),
                              onExpired: () => ref
                                  .read(chatProvider.notifier)
                                  .markPendingActionExpired(
                                    trackedAction.action.id,
                                  ),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            if (chatState != null && isRateLimited)
              _RateLimitBanner(message: resolvedL10n.chatRateLimitReached)
            else if (chatState != null && chatState.sendError != null)
              _SendErrorBanner(
                errorKind: chatState.sendError!,
                l10n: resolvedL10n,
                canRetry: chatState.canRetrySend,
                isRetrying: isSending,
                onRetry: _handleSend,
              ),
            if (voiceState.feedback != null)
              _VoiceFeedbackBanner(
                feedbackKind: voiceState.feedback!,
                l10n: resolvedL10n,
                onOpenSettings: () =>
                    ref.read(voiceInputProvider.notifier).openSettings(),
                onDismiss: () =>
                    ref.read(voiceInputProvider.notifier).dismissFeedback(),
              ),
            if (_autoSendSecondsLeft != null)
              _VoiceAutoSendBar(
                secondsLeft: _autoSendSecondsLeft!,
                locale: locale,
                l10n: resolvedL10n,
                onCancel: _cancelAutoSendCountdown,
              ),
            _ChatInputBar(
              controller: _inputController,
              focusNode: _inputFocusNode,
              enabled: canType,
              canSend: canSend,
              isSending: isSending,
              isVoiceListening: voiceState.isListening,
              isVoiceInitializing: voiceState.isInitializing,
              charCount: charCount,
              hintText: isRateLimited
                  ? resolvedL10n.chatInputDisabledTomorrowHint
                  : resolvedL10n.chatInputHint,
              counterText: resolvedL10n.chatCharCounter(
                localizeDigits('$charCount', locale),
                localizeDigits('$kMaxChatMessageLength', locale),
              ),
              listeningLabel: resolvedL10n.voiceListeningIndicator,
              voiceStartTooltip: resolvedL10n.voiceMicStartTooltip,
              voiceStopTooltip: resolvedL10n.voiceMicStopTooltip,
              sendTooltip: resolvedL10n.chatSendTooltip,
              onToggleVoice: () => _handleVoiceToggle(locale),
              onSend: _handleSend,
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckMedicineDialog extends StatefulWidget {
  final AppLocalizations l10n;

  const _CheckMedicineDialog({required this.l10n});

  @override
  State<_CheckMedicineDialog> createState() => _CheckMedicineDialogState();
}

class _CheckMedicineDialogState extends State<_CheckMedicineDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isNotEmpty) {
      Navigator.of(context).pop(trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    return AlertDialog(
      title: Text(l10n.chatCheckMedicineDialogTitle),
      content: TextField(
        key: const Key('check_medicine_name_input'),
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l10n.chatCheckMedicineFieldLabel,
          hintText: l10n.chatCheckMedicineFieldHint,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          key: const Key('check_medicine_cancel_button'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancelButton),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            return FilledButton(
              key: const Key('check_medicine_submit_button'),
              onPressed: value.text.trim().isEmpty ? null : _submit,
              child: Text(l10n.chatCheckMedicineSubmitButton),
            );
          },
        ),
      ],
    );
  }
}

class _DisclaimerBanner extends StatelessWidget {
  final String text;

  const _DisclaimerBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('chat_disclaimer_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatQuickChipItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _ChatQuickChipItem({
    required this.label,
    required this.icon,
    required this.onTap,
  });
}

class _ChatEmptyView extends StatelessWidget {
  final String title;
  final String subtitle;
  final String promptsHeader;
  final List<_ChatQuickChipItem> quickChips;
  final bool enabled;

  const _ChatEmptyView({
    required this.title,
    required this.subtitle,
    required this.promptsHeader,
    required this.quickChips,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('chat_empty_state'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 32,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                subtitle,
                style: theme.textTheme.bodyLarge?.copyWith(
                  height: 1.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                promptsHeader,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (int i = 0; i < quickChips.length; i++)
                    Semantics(
                      button: true,
                      enabled: enabled,
                      label: quickChips[i].label,
                      child: Material(
                        color: theme.cardTheme.color ??
                            theme.colorScheme.surfaceContainerLow,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.buttonBorder,
                          side: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('chat_quick_chip_$i'),
                          onTap: enabled ? quickChips[i].onTap : null,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                                vertical: AppSpacing.md,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    quickChips[i].icon,
                                    size: 18,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Flexible(
                                    child: Text(
                                      quickChips[i].label,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: enabled
                                            ? theme.colorScheme.onSurface
                                            : theme
                                                .colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceAutoSendBar extends StatelessWidget {
  final int secondsLeft;
  final String locale;
  final AppLocalizations l10n;
  final VoidCallback onCancel;

  const _VoiceAutoSendBar({
    required this.secondsLeft,
    required this.locale,
    required this.l10n,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final localizedSeconds = localizeDigits('$secondsLeft', locale);

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('voice_auto_send_bar'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.infoContainer,
          border: Border(
            top: BorderSide(
              color: colors.info.withValues(alpha: 0.45),
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.schedule_send_rounded,
              size: 20,
              color: colors.onInfoContainer,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                l10n.voiceAutoSendingLabel(localizedSeconds),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onInfoContainer,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Semantics(
              button: true,
              label: l10n.voiceAutoSendCancelSemantic,
              child: OutlinedButton(
                key: const Key('voice_auto_send_cancel_button'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(88, 48),
                  foregroundColor: colors.onInfoContainer,
                  side: BorderSide(color: colors.info),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                ),
                onPressed: onCancel,
                child: Text(l10n.actionCancelButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RateLimitBanner extends StatelessWidget {
  final String message;

  const _RateLimitBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return Container(
      key: const Key('chat_rate_limit_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: colors.warningContainer,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 22,
            color: colors.onWarningContainer,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onWarningContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SendErrorBanner extends StatelessWidget {
  final ChatSendErrorKind errorKind;
  final AppLocalizations l10n;
  final bool canRetry;
  final bool isRetrying;
  final VoidCallback onRetry;

  const _SendErrorBanner({
    required this.errorKind,
    required this.l10n,
    required this.canRetry,
    required this.isRetrying,
    required this.onRetry,
  });

  String _message() {
    switch (errorKind) {
      case ChatSendErrorKind.rateLimited:
        return l10n.chatRateLimitReached;
      case ChatSendErrorKind.llmUnavailable:
        return l10n.chatErrorLlmUnavailable;
      case ChatSendErrorKind.network:
        return l10n.chatErrorNetwork;
      case ChatSendErrorKind.serviceNotConfigured:
        return l10n.chatErrorServiceNotAvailable;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('chat_error_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.error.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 22,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              _message(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          if (canRetry) ...[
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonalIcon(
              key: const Key('chat_retry_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(96, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              ),
              onPressed: isRetrying ? null : onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n.retry),
            ),
          ],
        ],
      ),
    );
  }
}

class _VoiceFeedbackBanner extends StatelessWidget {
  final VoiceFeedbackKind feedbackKind;
  final AppLocalizations l10n;
  final VoidCallback onOpenSettings;
  final VoidCallback onDismiss;

  const _VoiceFeedbackBanner({
    required this.feedbackKind,
    required this.l10n,
    required this.onOpenSettings,
    required this.onDismiss,
  });

  String _message() {
    switch (feedbackKind) {
      case VoiceFeedbackKind.banglaUnavailable:
        return l10n.voiceBanglaUnavailable;
      case VoiceFeedbackKind.permissionDenied:
        return l10n.voicePermissionDenied;
      case VoiceFeedbackKind.permissionPermanentlyDenied:
        return l10n.voicePermissionPermanentlyDenied;
      case VoiceFeedbackKind.noSpeechDetected:
        return l10n.voiceNoSpeechDetected;
      case VoiceFeedbackKind.unavailableOnDevice:
        return l10n.voiceUnavailableOnDevice;
      case VoiceFeedbackKind.genericError:
        return l10n.voiceErrorGeneric;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final isWarningOnly = feedbackKind == VoiceFeedbackKind.banglaUnavailable ||
        feedbackKind == VoiceFeedbackKind.noSpeechDetected;
    final bgColor = isWarningOnly
        ? colors.warningContainer
        : theme.colorScheme.errorContainer;
    final fgColor = isWarningOnly
        ? colors.onWarningContainer
        : theme.colorScheme.onErrorContainer;
    final icon = isWarningOnly
        ? Icons.info_outline_rounded
        : Icons.mic_off_rounded;

    return Container(
      key: const Key('voice_feedback_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: fgColor),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              _message(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
            ),
          ),
          if (feedbackKind ==
              VoiceFeedbackKind.permissionPermanentlyDenied) ...[
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonal(
              key: const Key('voice_open_settings_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(88, 48),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              ),
              onPressed: onOpenSettings,
              child: Text(l10n.voiceOpenSettings),
            ),
          ],
          IconButton(
            key: const Key('voice_feedback_dismiss_button'),
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, color: fgColor, size: 20),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: l10n.dismiss,
          ),
        ],
      ),
    );
  }
}

class _ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool canSend;
  final bool isSending;
  final bool isVoiceListening;
  final bool isVoiceInitializing;
  final int charCount;
  final String hintText;
  final String counterText;
  final String listeningLabel;
  final String voiceStartTooltip;
  final String voiceStopTooltip;
  final String sendTooltip;
  final VoidCallback onToggleVoice;
  final VoidCallback onSend;

  const _ChatInputBar({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.canSend,
    required this.isSending,
    required this.isVoiceListening,
    required this.isVoiceInitializing,
    required this.charCount,
    required this.hintText,
    required this.counterText,
    required this.listeningLabel,
    required this.voiceStartTooltip,
    required this.voiceStopTooltip,
    required this.sendTooltip,
    required this.onToggleVoice,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final atLimit = charCount >= kMaxChatMessageLength;
    final inputBorderRadius = BorderRadius.circular(AppSpacing.xl);
    final idleBorderColor = isVoiceListening
        ? theme.colorScheme.error
        : theme.colorScheme.outlineVariant;
    final focusedBorderColor = isVoiceListening
        ? theme.colorScheme.error
        : theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isVoiceListening) VoiceListeningBanner(label: listeningLabel),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('chat_input_field'),
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 4,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  maxLength: kMaxChatMessageLength,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  buildCounter: (
                    _, {
                    required currentLength,
                    required isFocused,
                    maxLength,
                  }) =>
                      null,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    height: 1.45,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    filled: true,
                    fillColor: enabled
                        ? (theme.brightness == Brightness.dark
                            ? theme.colorScheme.surfaceContainerLow
                            : theme.colorScheme.surfaceContainerLowest)
                        : theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.6),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.md,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: inputBorderRadius,
                      borderSide: BorderSide(color: idleBorderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: inputBorderRadius,
                      borderSide: BorderSide(
                        color: idleBorderColor,
                        width: isVoiceListening ? 1.5 : 1.0,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: inputBorderRadius,
                      borderSide: BorderSide(
                        color: focusedBorderColor,
                        width: 1.8,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              VoiceInputButton(
                isListening: isVoiceListening,
                isInitializing: isVoiceInitializing,
                enabled: enabled,
                startTooltip: voiceStartTooltip,
                stopTooltip: voiceStopTooltip,
                onPressed: onToggleVoice,
              ),
              const SizedBox(width: AppSpacing.sm),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton.filled(
                  key: const Key('chat_send_button'),
                  onPressed: canSend ? onSend : null,
                  tooltip: sendTooltip,
                  iconSize: 22,
                  icon: isSending
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                counterText,
                key: const Key('chat_char_counter'),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: atLimit ? FontWeight.w700 : FontWeight.w500,
                  color: atLimit
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
