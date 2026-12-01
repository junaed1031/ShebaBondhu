import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sheba_bondhu/core/l10n/app_localizations.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/providers/chat_provider.dart';
import 'package:sheba_bondhu/features/chat/providers/voice_input_provider.dart';
import 'package:sheba_bondhu/features/chat/screens/chat_sessions_screen.dart';
import 'package:sheba_bondhu/features/chat/widgets/emergency_card.dart';
import 'package:sheba_bondhu/features/chat/widgets/message_bubble.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/chat/widgets/voice_input_button.dart';
import 'package:sheba_bondhu/features/readings/data/reading_utils.dart';
import 'package:sheba_bondhu/shared/widgets/app_top_bar.dart';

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

  @override
  void initState() {
    super.initState();
    _inputController.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _scrollController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    if (!_applyingVoiceText && ref.read(voiceInputProvider).isListening) {
      _voiceBaseText = _inputController.text;
    }
    setState(() {});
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
        );
  }

  Future<void> _handleSend() async {
    final chatState = ref.read(chatProvider).value;
    final now = ref.read(chatClockProvider)();
    final text = _inputController.text;
    if (chatState == null ||
        chatState.isSending ||
        chatState.isRateLimitedAt(now) ||
        text.trim().isEmpty ||
        text.characters.length > kMaxChatMessageLength) {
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
        .sendMessage(text, location: location);
    if (!mounted) return;
    if (sent) {
      _inputController.clear();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = l10n?.localeName ?? 'bn';
    final chatAsync = ref.watch(chatProvider);
    final voiceState = ref.watch(voiceInputProvider);
    final now = ref.watch(chatClockProvider)();

    ref.listen<AsyncValue<ChatViewState>>(chatProvider, (prev, next) {
      final prevData = prev?.value;
      final nextData = next.value;
      if (nextData == null) return;

      if (prevData != null &&
          prevData.activeSessionId != nextData.activeSessionId &&
          ref.read(voiceInputProvider).isListening) {
        unawaited(ref.read(voiceInputProvider.notifier).stopListening());
      }

      final loadedInitially = prevData == null && nextData.messages.isNotEmpty;
      final switchedSession = prevData != null &&
          prevData.activeSessionId != nextData.activeSessionId &&
          nextData.messages.isNotEmpty;
      final appendedMessages = prevData != null &&
          nextData.messages.length > prevData.messages.length;
      final startedTyping =
          prevData != null && !prevData.isSending && nextData.isSending;

      if (loadedInitially || switchedSession) {
        _scrollToBottom(animated: false);
      } else if (appendedMessages || startedTyping) {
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

    final resolvedL10n =
        l10n ?? lookupAppLocalizations(const Locale('bn'));

    return Scaffold(
      appBar: AppTopBar(
        title: resolvedL10n.navShebaAi,
        actions: [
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
            _DisclaimerBanner(
              text: l10n?.chatDisclaimer ??
                  'This is guidance, not a diagnosis. In an emergency call 999.',
            ),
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
                loading: () => _ChatLoadingView(
                  label: l10n?.chatLoadingMessages ?? 'Loading conversation...',
                ),
                error: (err, _) => _ChatErrorView(
                  message: l10n?.chatLoadError ??
                      'Could not load conversation. Please try again.',
                  retryLabel: l10n?.retry ?? 'Retry',
                  onRetry: () =>
                      ref.read(chatProvider.notifier).retryInitialLoad(),
                ),
                data: (data) {
                  if (data.messages.isEmpty && !data.isSending) {
                    return _ChatEmptyView(
                      title: l10n?.chatEmptyTitle ?? 'Ask Sheba AI',
                      subtitle: l10n?.chatEmptySubtitle ??
                          'Ask a question about your health or symptoms in Bangla or English.',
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
                      horizontal: 16,
                      vertical: 12,
                    ),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      if (index >= data.messages.length) {
                        return TypingIndicatorBubble(
                          label: l10n?.chatTypingIndicator ??
                              'Sheba AI is typing...',
                        );
                      }
                      final msg = data.messages[index];
                      final yellowResolution = !msg.isUser
                          ? mapSeverityToCard(
                              severity: msg.severity,
                              metadata: msg.metadata,
                            )
                          : const SeverityCardResolution.none();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MessageBubble(
                            message: msg,
                            locale: locale,
                            copiedNotice:
                                l10n?.chatMessageCopied ?? 'Message copied',
                            copyTooltip: l10n?.chatCopyTooltip ??
                                'Long press to copy message',
                          ),
                          if (yellowResolution.kind == SeverityCardKind.yellow)
                            YellowDoctorCard(
                              key: Key('yellow_card_${msg.id}'),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            if (chatState != null && isRateLimited)
              _RateLimitBanner(
                message: l10n?.chatRateLimitReached ??
                    "You have reached today's chat limit. Please try again tomorrow.",
              )
            else if (chatState != null && chatState.sendError != null)
              _SendErrorBanner(
                errorKind: chatState.sendError!,
                l10n: l10n,
                canRetry: chatState.canRetrySend,
                isRetrying: isSending,
                onRetry: _handleSend,
              ),
            if (voiceState.feedback != null)
              _VoiceFeedbackBanner(
                feedbackKind: voiceState.feedback!,
                l10n: l10n,
                onOpenSettings: () =>
                    ref.read(voiceInputProvider.notifier).openSettings(),
                onDismiss: () =>
                    ref.read(voiceInputProvider.notifier).dismissFeedback(),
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
              locale: locale,
              hintText: isRateLimited
                  ? (l10n?.chatInputDisabledTomorrowHint ??
                      'Daily limit reached — available again tomorrow')
                  : (l10n?.chatInputHint ?? 'Type your health question...'),
              counterText: l10n?.chatCharCounter(
                    localizeDigits('$charCount', locale),
                    localizeDigits('$kMaxChatMessageLength', locale),
                  ) ??
                  '${localizeDigits('$charCount', locale)}/${localizeDigits('$kMaxChatMessageLength', locale)}',
              listeningLabel: l10n?.voiceListeningIndicator ??
                  'Listening... Tap mic to stop',
              voiceStartTooltip:
                  l10n?.voiceMicStartTooltip ?? 'Start voice input',
              voiceStopTooltip:
                  l10n?.voiceMicStopTooltip ?? 'Stop voice input',
              sendTooltip: l10n?.chatSendTooltip ?? 'Send message',
              onToggleVoice: () => _handleVoiceToggle(locale),
              onSend: _handleSend,
            ),
          ],
        ),
      ),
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.75),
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
            size: 20,
            color: theme.colorScheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatLoadingView extends StatelessWidget {
  final String label;

  const _ChatLoadingView({required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('chat_loading_state'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(strokeWidth: 3),
            const SizedBox(height: 16),
            Text(
              label,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 17,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatErrorView extends StatelessWidget {
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  const _ChatErrorView({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('chat_load_error_state'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              key: const Key('chat_load_retry_button'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(140, 48),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatEmptyView extends StatelessWidget {
  final String title;
  final String subtitle;

  const _ChatEmptyView({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('chat_empty_state'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 42,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 16.5,
                height: 1.45,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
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
    return Container(
      key: const Key('chat_rate_limit_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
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
            color: theme.colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onTertiaryContainer,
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
  final AppLocalizations? l10n;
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
        return l10n?.chatRateLimitReached ??
            "You have reached today's chat limit. Please try again tomorrow.";
      case ChatSendErrorKind.llmUnavailable:
        return l10n?.chatErrorLlmUnavailable ??
            'AI assistant is temporarily unavailable. Please try again later.';
      case ChatSendErrorKind.network:
        return l10n?.chatErrorNetwork ??
            'No internet connection. Please try again.';
      case ChatSendErrorKind.serviceNotConfigured:
        return l10n?.chatErrorServiceNotAvailable ??
            'Service is currently not available.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('chat_error_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _message(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          if (canRetry) ...[
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              key: const Key('chat_retry_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(96, 48),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: isRetrying ? null : onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l10n?.retry ?? 'Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

class _VoiceFeedbackBanner extends StatelessWidget {
  final VoiceFeedbackKind feedbackKind;
  final AppLocalizations? l10n;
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
        return l10n?.voiceBanglaUnavailable ??
            'Bangla voice input is not available on this phone, please type';
      case VoiceFeedbackKind.permissionDenied:
        return l10n?.voicePermissionDenied ??
            'Microphone permission was denied. Please allow microphone access or type your message.';
      case VoiceFeedbackKind.permissionPermanentlyDenied:
        return l10n?.voicePermissionPermanentlyDenied ??
            'Microphone permission is turned off. Open Settings to allow microphone access, or type your message.';
      case VoiceFeedbackKind.noSpeechDetected:
        return l10n?.voiceNoSpeechDetected ??
            'No speech detected. Tap the microphone to try again, or type your message.';
      case VoiceFeedbackKind.unavailableOnDevice:
        return l10n?.voiceUnavailableOnDevice ??
            'Voice input is not available on this phone, please type.';
      case VoiceFeedbackKind.genericError:
        return l10n?.voiceErrorGeneric ??
            'Voice input could not complete. Please try again or type your message.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWarningOnly = feedbackKind == VoiceFeedbackKind.banglaUnavailable ||
        feedbackKind == VoiceFeedbackKind.noSpeechDetected;
    final bgColor = isWarningOnly
        ? theme.colorScheme.secondaryContainer
        : theme.colorScheme.errorContainer;
    final fgColor = isWarningOnly
        ? theme.colorScheme.onSecondaryContainer
        : theme.colorScheme.onErrorContainer;
    final icon = isWarningOnly
        ? Icons.info_outline_rounded
        : Icons.mic_off_rounded;

    return Container(
      key: const Key('voice_feedback_banner'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _message(),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
            ),
          ),
          if (feedbackKind ==
              VoiceFeedbackKind.permissionPermanentlyDenied) ...[
            const SizedBox(width: 8),
            FilledButton.tonal(
              key: const Key('voice_open_settings_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(88, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: onOpenSettings,
              child: Text(l10n?.voiceOpenSettings ?? 'Open Settings'),
            ),
          ],
          IconButton(
            key: const Key('voice_feedback_dismiss_button'),
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, color: fgColor, size: 20),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            tooltip: l10n?.dismiss ?? 'Dismiss',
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
  final String locale;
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
    required this.locale,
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

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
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
                  maxLines: 5,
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
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.4,
                  ),
                  decoration: InputDecoration(
                    hintText: hintText,
                    hintStyle: TextStyle(
                      fontSize: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    filled: true,
                    fillColor: enabled
                        ? theme.colorScheme.surfaceContainerLow
                        : theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.6),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(
                        color: theme.colorScheme.primary,
                        width: 1.8,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              VoiceInputButton(
                isListening: isVoiceListening,
                isInitializing: isVoiceInitializing,
                enabled: enabled,
                startTooltip: voiceStartTooltip,
                stopTooltip: voiceStopTooltip,
                onPressed: onToggleVoice,
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 52,
                height: 52,
                child: IconButton.filled(
                  key: const Key('chat_send_button'),
                  onPressed: canSend ? onSend : null,
                  tooltip: sendTooltip,
                  iconSize: 24,
                  icon: isSending
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: theme.colorScheme.onPrimary,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                counterText,
                key: const Key('chat_char_counter'),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: atLimit ? FontWeight.bold : FontWeight.w500,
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
