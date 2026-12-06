import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceLocaleSelection {
  final String localeId;
  final bool isBanglaUnavailable;

  const VoiceLocaleSelection({
    required this.localeId,
    required this.isBanglaUnavailable,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is VoiceLocaleSelection &&
          runtimeType == other.runtimeType &&
          localeId == other.localeId &&
          isBanglaUnavailable == other.isBanglaUnavailable;

  @override
  int get hashCode => Object.hash(localeId, isBanglaUnavailable);
}

String _normalizeLocaleTag(String tag) =>
    tag.trim().toLowerCase().replaceAll('-', '_');

/// Pure function: resolves the speech recognition locale ID for the given
/// [appLanguage] and device [availableLocaleIds].
///
/// Uses `"bn_BD"` when [appLanguage] is Bangla and the device supports it,
/// otherwise `"en_US"`. When Bangla is requested but unavailable on the device,
/// [VoiceLocaleSelection.isBanglaUnavailable] is `true`.
VoiceLocaleSelection resolveVoiceLocale({
  required String appLanguage,
  required Iterable<String> availableLocaleIds,
}) {
  final normalizedAppLang = _normalizeLocaleTag(appLanguage);
  final wantsBangla =
      normalizedAppLang == 'bn' || normalizedAppLang.startsWith('bn_');
  if (!wantsBangla) {
    return const VoiceLocaleSelection(
      localeId: 'en_US',
      isBanglaUnavailable: false,
    );
  }

  final supportsBanglaBd = availableLocaleIds.any((id) {
    final normalized = _normalizeLocaleTag(id);
    return normalized == 'bn_bd' || normalized == 'bn' || normalized == 'bn_';
  });

  if (supportsBanglaBd) {
    return const VoiceLocaleSelection(
      localeId: 'bn_BD',
      isBanglaUnavailable: false,
    );
  }

  return const VoiceLocaleSelection(
    localeId: 'en_US',
    isBanglaUnavailable: true,
  );
}

/// Pure function: returns `"bn_BD"` when [appLanguage] is Bangla and supported
/// by [availableLocaleIds], otherwise `"en_US"`.
String selectSpeechLocaleId({
  required String appLanguage,
  required Iterable<String> availableLocaleIds,
}) {
  return resolveVoiceLocale(
    appLanguage: appLanguage,
    availableLocaleIds: availableLocaleIds,
  ).localeId;
}

enum SpeechInitOutcome {
  ready,
  permissionDenied,
  recognizerUnavailable,
  error,
}

enum VoiceFeedbackKind {
  banglaUnavailable,
  permissionDenied,
  permissionPermanentlyDenied,
  noSpeechDetected,
  unavailableOnDevice,
  genericError,
}

abstract class SpeechEngine {
  Future<SpeechInitOutcome> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMsg, bool permanent) onError,
  });

  Future<List<String>> availableLocaleIds();

  Future<bool> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
  });

  Future<void> stop();

  Future<void> cancel();

  Future<bool> shouldShowRecordAudioRationale();

  Future<bool> openAppSettings();
}

class DeviceSpeechEngine implements SpeechEngine {
  static const MethodChannel _permissionsChannel = MethodChannel(
    'com.shebabondhu.sheba_bondhu/speech_permissions',
  );

  final SpeechToText _speech;

  DeviceSpeechEngine({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  bool get _isWidgetTestBinding {
    try {
      return WidgetsBinding.instance.runtimeType
          .toString()
          .contains('TestWidgetsFlutterBinding');
    } catch (_) {
      return false;
    }
  }

  @override
  Future<SpeechInitOutcome> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorMsg, bool permanent) onError,
  }) async {
    if (_isWidgetTestBinding) {
      return SpeechInitOutcome.recognizerUnavailable;
    }

    _speech.statusListener = onStatus;
    _speech.errorListener = (err) => onError(err.errorMsg, err.permanent);

    if (_speech.isAvailable) {
      return SpeechInitOutcome.ready;
    }

    try {
      final available = await _speech.initialize(
        onStatus: onStatus,
        onError: (err) => onError(err.errorMsg, err.permanent),
        debugLogging: false,
        options: [SpeechToText.androidNoBluetooth],
      );
      if (available) {
        return SpeechInitOutcome.ready;
      }
      final hasPerm = await _speech.hasPermission;
      return hasPerm
          ? SpeechInitOutcome.recognizerUnavailable
          : SpeechInitOutcome.permissionDenied;
    } on PlatformException catch (e) {
      if (e.code == 'recognizerNotAvailable') {
        return SpeechInitOutcome.recognizerUnavailable;
      }
      return SpeechInitOutcome.error;
    } catch (_) {
      return SpeechInitOutcome.error;
    }
  }

  @override
  Future<List<String>> availableLocaleIds() async {
    if (_isWidgetTestBinding) {
      return const [];
    }
    try {
      final locales = await _speech.locales().timeout(
            const Duration(seconds: 3),
            onTimeout: () => const <LocaleName>[],
          );
      return locales.map((l) => l.localeId).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> listen({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
  }) async {
    if (_isWidgetTestBinding) {
      return false;
    }
    try {
      await _speech.listen(
        onResult: (res) => onResult(res.recognizedWords, res.finalResult),
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );
      return true;
    } on ListenFailedException {
      return false;
    } on SpeechToTextNotInitializedException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    if (_isWidgetTestBinding) return;
    try {
      await _speech.stop();
    } catch (_) {}
  }

  @override
  Future<void> cancel() async {
    if (_isWidgetTestBinding) return;
    try {
      await _speech.cancel();
    } catch (_) {}
  }

  @override
  Future<bool> shouldShowRecordAudioRationale() async {
    if (_isWidgetTestBinding) {
      return false;
    }
    try {
      final result = await _permissionsChannel.invokeMethod<bool>(
        'shouldShowRecordAudioRationale',
      );
      return result ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> openAppSettings() async {
    if (_isWidgetTestBinding) {
      return false;
    }
    try {
      final opened = await _permissionsChannel.invokeMethod<bool>(
        'openAppSettings',
      );
      if (opened == true) {
        return true;
      }
    } on MissingPluginException {
      // Fallback to Geolocator.openAppSettings below.
    } catch (_) {
      // Fallback to Geolocator.openAppSettings below.
    }

    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}

final speechEngineProvider = Provider<SpeechEngine>((ref) {
  return DeviceSpeechEngine();
});

class VoiceInputState {
  final bool isListening;
  final bool isInitializing;
  final VoiceFeedbackKind? feedback;
  final String? activeLocaleId;

  const VoiceInputState({
    this.isListening = false,
    this.isInitializing = false,
    this.feedback,
    this.activeLocaleId,
  });

  VoiceInputState copyWith({
    bool? isListening,
    bool? isInitializing,
    VoiceFeedbackKind? feedback,
    bool clearFeedback = false,
    String? activeLocaleId,
    bool clearActiveLocaleId = false,
  }) {
    return VoiceInputState(
      isListening: isListening ?? this.isListening,
      isInitializing: isInitializing ?? this.isInitializing,
      feedback: clearFeedback ? null : (feedback ?? this.feedback),
      activeLocaleId: clearActiveLocaleId
          ? null
          : (activeLocaleId ?? this.activeLocaleId),
    );
  }
}

class VoiceInputNotifier extends Notifier<VoiceInputState> {
  bool _stoppedByUser = false;
  bool _receivedAnyWords = false;
  bool _finishedNotified = false;
  String _activeAppLanguage = 'en';
  void Function(String recognizedWords)? _activeOnWords;
  VoidCallback? _activeFallbackToTyping;
  VoidCallback? _activeOnFinished;

  SpeechEngine get _engine => ref.read(speechEngineProvider);

  @override
  VoiceInputState build() {
    final engine = ref.watch(speechEngineProvider);
    ref.onDispose(() {
      _activeOnWords = null;
      _activeFallbackToTyping = null;
      _activeOnFinished = null;
      unawaited(engine.cancel());
    });
    return const VoiceInputState();
  }

  void _notifyFinishedIfEligible() {
    if (_finishedNotified || _stoppedByUser || !_receivedAnyWords) {
      return;
    }
    _finishedNotified = true;
    _activeOnFinished?.call();
  }

  Future<void> toggleListening({
    required String appLanguage,
    required void Function(String recognizedWords) onWords,
    required VoidCallback onFallbackToTyping,
    VoidCallback? onFinished,
  }) async {
    if (state.isInitializing) {
      return;
    }
    if (state.isListening) {
      await stopListening();
      return;
    }

    _stoppedByUser = false;
    _receivedAnyWords = false;
    _finishedNotified = false;
    _activeAppLanguage = appLanguage;
    _activeOnWords = onWords;
    _activeFallbackToTyping = onFallbackToTyping;
    _activeOnFinished = onFinished;

    state = const VoiceInputState(
      isListening: false,
      isInitializing: true,
    );

    final initOutcome = await _engine.initialize(
      onStatus: _handleStatus,
      onError: _handleError,
    );
    if (!ref.mounted) return;

    switch (initOutcome) {
      case SpeechInitOutcome.ready:
        break;
      case SpeechInitOutcome.permissionDenied:
        final showRationale = await _engine.shouldShowRecordAudioRationale();
        if (!ref.mounted) return;
        state = VoiceInputState(
          isListening: false,
          isInitializing: false,
          feedback: showRationale
              ? VoiceFeedbackKind.permissionDenied
              : VoiceFeedbackKind.permissionPermanentlyDenied,
        );
        onFallbackToTyping();
        return;
      case SpeechInitOutcome.recognizerUnavailable:
        state = const VoiceInputState(
          isListening: false,
          isInitializing: false,
          feedback: VoiceFeedbackKind.unavailableOnDevice,
        );
        onFallbackToTyping();
        return;
      case SpeechInitOutcome.error:
        state = const VoiceInputState(
          isListening: false,
          isInitializing: false,
          feedback: VoiceFeedbackKind.genericError,
        );
        onFallbackToTyping();
        return;
    }

    final localeIds = await _engine.availableLocaleIds();
    if (!ref.mounted) return;

    final selection = resolveVoiceLocale(
      appLanguage: appLanguage,
      availableLocaleIds: localeIds,
    );

    if (selection.isBanglaUnavailable) {
      state = const VoiceInputState(
        isListening: false,
        isInitializing: false,
        feedback: VoiceFeedbackKind.banglaUnavailable,
      );
      onFallbackToTyping();
      return;
    }

    state = VoiceInputState(
      isListening: true,
      isInitializing: false,
      activeLocaleId: selection.localeId,
    );

    final started = await _engine.listen(
      localeId: selection.localeId,
      onResult: (words, isFinal) {
        if (!ref.mounted) return;
        if (words.trim().isNotEmpty) {
          _receivedAnyWords = true;
        }
        if (_receivedAnyWords || words.isNotEmpty) {
          _activeOnWords?.call(words);
        }
        if (isFinal) {
          state = state.copyWith(
            isListening: false,
            isInitializing: false,
          );
          _notifyFinishedIfEligible();
        }
      },
    );

    if (!ref.mounted) return;
    if (!started) {
      state = const VoiceInputState(
        isListening: false,
        isInitializing: false,
        feedback: VoiceFeedbackKind.genericError,
      );
      onFallbackToTyping();
    }
  }

  Future<void> stopListening() async {
    if (!state.isListening && !state.isInitializing) {
      return;
    }
    _stoppedByUser = true;
    state = state.copyWith(
      isListening: false,
      isInitializing: false,
    );
    await _engine.stop();
  }

  void dismissFeedback() {
    if (state.feedback != null) {
      state = state.copyWith(clearFeedback: true);
    }
  }

  Future<void> openSettings() async {
    await _engine.openAppSettings();
  }

  Future<void> _handleError(String errorMsg, bool permanent) async {
    if (!ref.mounted) return;
    if (_stoppedByUser && !state.isListening) {
      return;
    }

    final normalized = errorMsg.trim().toLowerCase();
    if (normalized == 'error_no_match' || normalized == 'error_speech_timeout') {
      state = state.copyWith(
        isListening: false,
        isInitializing: false,
        feedback: _receivedAnyWords ? null : VoiceFeedbackKind.noSpeechDetected,
        clearFeedback: _receivedAnyWords,
      );
      return;
    }

    if (normalized == 'error_permission') {
      final showRationale = await _engine.shouldShowRecordAudioRationale();
      if (!ref.mounted) return;
      state = state.copyWith(
        isListening: false,
        isInitializing: false,
        feedback: showRationale
            ? VoiceFeedbackKind.permissionDenied
            : VoiceFeedbackKind.permissionPermanentlyDenied,
      );
      _activeFallbackToTyping?.call();
      return;
    }

    final normalizedAppLang = _normalizeLocaleTag(_activeAppLanguage);
    final wantsBangla =
        normalizedAppLang == 'bn' || normalizedAppLang.startsWith('bn_');
    if (wantsBangla &&
        (normalized == 'error_language_not_supported' ||
            normalized == 'error_language_unavailable')) {
      state = state.copyWith(
        isListening: false,
        isInitializing: false,
        feedback: VoiceFeedbackKind.banglaUnavailable,
      );
      _activeFallbackToTyping?.call();
      return;
    }

    state = state.copyWith(
      isListening: false,
      isInitializing: false,
      feedback: VoiceFeedbackKind.genericError,
    );
    _activeFallbackToTyping?.call();
  }

  void _handleStatus(String status) {
    if (!ref.mounted) return;
    if (status == SpeechToText.doneStatus) {
      if (!_stoppedByUser && !_receivedAnyWords && state.feedback == null) {
        state = state.copyWith(
          isListening: false,
          isInitializing: false,
          feedback: VoiceFeedbackKind.noSpeechDetected,
        );
      } else {
        state = state.copyWith(
          isListening: false,
          isInitializing: false,
        );
        _notifyFinishedIfEligible();
      }
    } else if (status == SpeechToText.notListeningStatus) {
      state = state.copyWith(
        isListening: false,
        isInitializing: false,
      );
    }
  }
}

final voiceInputProvider =
    NotifierProvider.autoDispose<VoiceInputNotifier, VoiceInputState>(
  VoiceInputNotifier.new,
);
