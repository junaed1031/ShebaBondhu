import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheba_bondhu/core/network/api_exceptions.dart';
import 'package:sheba_bondhu/core/utils/location_service.dart';
import 'package:sheba_bondhu/features/auth/providers/auth_provider.dart';
import 'package:sheba_bondhu/features/chat/data/chat_models.dart';
import 'package:sheba_bondhu/features/chat/data/chat_repository.dart';
import 'package:sheba_bondhu/features/chat/widgets/severity_banner.dart';
import 'package:sheba_bondhu/features/doctor/providers/appointment_provider.dart';
import 'package:sheba_bondhu/features/medicine/providers/medicine_provider.dart';
import 'package:sheba_bondhu/features/readings/providers/reading_provider.dart';

typedef ClockFn = DateTime Function();

final chatClockProvider = Provider<ClockFn>((ref) => DateTime.now);

/// Computes the next Asia/Dhaka (UTC+06:00) midnight in UTC.
DateTime nextDhakaMidnightUtc(DateTime now) {
  final dhakaNow = now.toUtc().add(const Duration(hours: 6));
  return DateTime.utc(dhakaNow.year, dhakaNow.month, dhakaNow.day)
      .add(const Duration(days: 1))
      .subtract(const Duration(hours: 6));
}

enum ChatSendErrorKind {
  rateLimited,
  llmUnavailable,
  network,
  serviceNotConfigured,
}

ChatSendErrorKind classifyChatSendError(Object err) {
  final ApiException apiErr;
  if (err is ApiException) {
    apiErr = err;
  } else if (err is DioException) {
    apiErr = ApiException.fromDioException(err);
  } else {
    return ChatSendErrorKind.network;
  }

  if (apiErr.statusCode == 429 || apiErr.code == 'RATE_LIMITED') {
    return ChatSendErrorKind.rateLimited;
  }
  if (apiErr.code == 'LLM_NOT_CONFIGURED') {
    return ChatSendErrorKind.serviceNotConfigured;
  }
  if (apiErr.code == 'NETWORK_ERROR' || apiErr.statusCode == null) {
    return ChatSendErrorKind.network;
  }
  if (apiErr.code == 'LLM_UNAVAILABLE' || apiErr.statusCode == 503) {
    return ChatSendErrorKind.llmUnavailable;
  }
  return ChatSendErrorKind.llmUnavailable;
}

String? _extractApiErrorCode(Object err) {
  if (err is ApiException) {
    return err.code;
  }
  if (err is DioException) {
    return ApiException.fromDioException(err).code;
  }
  return null;
}

enum PendingActionUiStatus {
  pending,
  confirming,
  cancelling,
  confirmed,
  cancelled,
  expired,
  alreadyDone,
}

enum PendingActionErrorKind {
  expired,
  alreadyDone,
  failed,
}

class TrackedPendingAction {
  final PendingActionModel action;
  final String anchorMessageId;
  final PendingActionUiStatus status;
  final PendingActionErrorKind? errorKind;

  const TrackedPendingAction({
    required this.action,
    required this.anchorMessageId,
    this.status = PendingActionUiStatus.pending,
    this.errorKind,
  });

  bool get isTerminal =>
      status == PendingActionUiStatus.confirmed ||
      status == PendingActionUiStatus.cancelled ||
      status == PendingActionUiStatus.expired ||
      status == PendingActionUiStatus.alreadyDone;

  bool get isBusy =>
      status == PendingActionUiStatus.confirming ||
      status == PendingActionUiStatus.cancelling;

  TrackedPendingAction copyWith({
    PendingActionUiStatus? status,
    PendingActionErrorKind? errorKind,
    bool clearErrorKind = false,
  }) {
    return TrackedPendingAction(
      action: action,
      anchorMessageId: anchorMessageId,
      status: status ?? this.status,
      errorKind: clearErrorKind ? null : (errorKind ?? this.errorKind),
    );
  }
}

class PendingSummarySheetRequest {
  final String messageId;
  final int days;
  final String? note;

  const PendingSummarySheetRequest({
    required this.messageId,
    this.days = 14,
    this.note,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PendingSummarySheetRequest &&
        other.messageId == messageId &&
        other.days == days &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(messageId, days, note);
}

class ChatViewState {
  final String? activeSessionId;
  final List<ChatMessageModel> messages;
  final bool isSending;
  final ChatSendErrorKind? sendError;
  final DateTime? rateLimitedUntilUtc;
  final SeverityCardResolution? activeEmergency;
  final LocationCoordinates? lastLocation;
  final Map<String, TrackedPendingAction> pendingActionsByMessageId;
  final PendingSummarySheetRequest? pendingSummarySheetRequest;

  const ChatViewState({
    required this.activeSessionId,
    required this.messages,
    this.isSending = false,
    this.sendError,
    this.rateLimitedUntilUtc,
    this.activeEmergency,
    this.lastLocation,
    this.pendingActionsByMessageId = const {},
    this.pendingSummarySheetRequest,
  });

  bool isRateLimitedAt(DateTime now) {
    final until = rateLimitedUntilUtc;
    if (until == null) return false;
    return now.toUtc().isBefore(until);
  }

  bool get canRetrySend =>
      sendError == ChatSendErrorKind.llmUnavailable ||
      sendError == ChatSendErrorKind.network;

  ChatViewState copyWith({
    String? activeSessionId,
    bool clearActiveSessionId = false,
    List<ChatMessageModel>? messages,
    bool? isSending,
    ChatSendErrorKind? sendError,
    bool clearSendError = false,
    DateTime? rateLimitedUntilUtc,
    bool clearRateLimit = false,
    SeverityCardResolution? activeEmergency,
    bool clearActiveEmergency = false,
    LocationCoordinates? lastLocation,
    bool clearLastLocation = false,
    Map<String, TrackedPendingAction>? pendingActionsByMessageId,
    PendingSummarySheetRequest? pendingSummarySheetRequest,
    bool clearPendingSummarySheetRequest = false,
  }) {
    return ChatViewState(
      activeSessionId: clearActiveSessionId
          ? null
          : (activeSessionId ?? this.activeSessionId),
      messages: messages ?? this.messages,
      isSending: isSending ?? this.isSending,
      sendError: clearSendError ? null : (sendError ?? this.sendError),
      rateLimitedUntilUtc: clearRateLimit
          ? null
          : (rateLimitedUntilUtc ?? this.rateLimitedUntilUtc),
      activeEmergency: clearActiveEmergency
          ? null
          : (activeEmergency ?? this.activeEmergency),
      lastLocation:
          clearLastLocation ? null : (lastLocation ?? this.lastLocation),
      pendingActionsByMessageId:
          pendingActionsByMessageId ?? this.pendingActionsByMessageId,
      pendingSummarySheetRequest: clearPendingSummarySheetRequest
          ? null
          : (pendingSummarySheetRequest ?? this.pendingSummarySheetRequest),
    );
  }
}

class ChatNotifier extends AsyncNotifier<ChatViewState> {
  Timer? _rateLimitResetTimer;

  @override
  FutureOr<ChatViewState> build() async {
    ref.watch(sessionProvider.select((s) => s.userProfile?.uid));
    ref.onDispose(() {
      _rateLimitResetTimer?.cancel();
      _rateLimitResetTimer = null;
    });

    final repo = ref.watch(chatRepositoryProvider);
    return _loadLatestOrEmpty(repo);
  }

  DateTime? _preservedActiveRateLimit() {
    final until = state.value?.rateLimitedUntilUtc;
    if (until == null) return null;
    final now = ref.read(chatClockProvider)();
    return now.toUtc().isBefore(until) ? until : null;
  }

  Future<ChatViewState> _loadLatestOrEmpty(
    ChatRepository repo, {
    DateTime? rateLimitedUntilUtc,
  }) async {
    final sessionsRes = await repo.getSessions(limit: 20);
    if (sessionsRes.sessions.isEmpty) {
      return ChatViewState(
        activeSessionId: null,
        messages: const [],
        rateLimitedUntilUtc: rateLimitedUntilUtc,
      );
    }
    final latest = sessionsRes.sessions.first;
    final messages = await repo.getAllSessionMessages(latest.id);
    return ChatViewState(
      activeSessionId: latest.id,
      messages: messages,
      rateLimitedUntilUtc: rateLimitedUntilUtc,
    );
  }

  Future<void> retryInitialLoad() async {
    final preservedLimit = _preservedActiveRateLimit();
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(chatRepositoryProvider);
      return _loadLatestOrEmpty(repo, rateLimitedUntilUtc: preservedLimit);
    });
  }

  Future<void> openSession(String sessionId) async {
    final preservedLimit = _preservedActiveRateLimit();
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(chatRepositoryProvider);
      final messages = await repo.getAllSessionMessages(sessionId);
      return ChatViewState(
        activeSessionId: sessionId,
        messages: messages,
        rateLimitedUntilUtc: preservedLimit,
      );
    });
  }

  void startNewChat() {
    final preservedLimit = _preservedActiveRateLimit();
    state = AsyncValue.data(
      ChatViewState(
        activeSessionId: null,
        messages: const [],
        rateLimitedUntilUtc: preservedLimit,
      ),
    );
  }

  void _scheduleRateLimitReset(DateTime untilUtc, DateTime now) {
    _rateLimitResetTimer?.cancel();
    final delay = untilUtc.difference(now.toUtc());
    if (delay <= Duration.zero) return;

    _rateLimitResetTimer = Timer(
      delay + const Duration(milliseconds: 50),
      () {
        if (!ref.mounted) return;
        final current = state.value;
        if (current == null) return;
        state = AsyncValue.data(
          current.copyWith(
            clearRateLimit: true,
            clearSendError: current.sendError == ChatSendErrorKind.rateLimited,
          ),
        );
      },
    );
  }

  /// Sends a message to Sheba AI.
  ///
  /// Returns `true` only when the server persisted the turn (`200 OK`) so the
  /// caller can clear the input field safely. On error, existing messages are
  /// untouched and `false` is returned so the input text remains for retry
  /// without duplicating messages.
  Future<bool> sendMessage(
    String rawText, {
    LocationCoordinates? location,
  }) async {
    final current = state.value;
    if (current == null || current.isSending) return false;

    final now = ref.read(chatClockProvider)();
    if (current.isRateLimitedAt(now)) {
      return false;
    }

    final trimmed = rawText.trim();
    if (trimmed.isEmpty || rawText.characters.length > kMaxChatMessageLength) {
      return false;
    }

    state = AsyncValue.data(
      current.copyWith(
        isSending: true,
        clearSendError: true,
      ),
    );

    final repo = ref.read(chatRepositoryProvider);
    final language = ref.read(sessionProvider).userProfile?.language;

    try {
      final res = await repo.sendMessage(
        content: trimmed,
        sessionId: current.activeSessionId,
        language: language,
        location: location,
      );
      if (!ref.mounted) return false;

      final existingIds = current.messages
          .map((m) => m.id)
          .where((id) => id.isNotEmpty)
          .toSet();
      final updatedMessages = List<ChatMessageModel>.from(current.messages);
      for (final msg in [res.userMessage, res.assistantMessage]) {
        if (msg.id.isEmpty || existingIds.add(msg.id)) {
          updatedMessages.add(msg);
        }
      }

      final resolution = mapSeverityToCard(
        severity: res.severity,
        reasonCode: res.reasonCode,
        metadata: res.assistantMessage.metadata,
        guardianNotified: res.guardianNotified,
        hasGuardians: res.hasGuardians,
      );
      final nextEmergency = (resolution.kind == SeverityCardKind.red ||
              resolution.kind == SeverityCardKind.selfHarm)
          ? resolution
          : current.activeEmergency;

      final updatedPendingActions = Map<String, TrackedPendingAction>.from(
        current.pendingActionsByMessageId,
      );
      final actionStatusMeta =
          res.assistantMessage.metadata['action_status']?.toString();
      final resolvedActionId =
          res.assistantMessage.metadata['action_id']?.toString();

      if (res.reasonCode == 'action_confirmed' ||
          actionStatusMeta == 'confirmed') {
        _markTrackedActions(
          updatedPendingActions,
          actionId: resolvedActionId,
          status: PendingActionUiStatus.confirmed,
        );
        _refreshDomainProviders();
      } else if (res.reasonCode == 'action_cancelled' ||
          actionStatusMeta == 'cancelled') {
        _markTrackedActions(
          updatedPendingActions,
          actionId: resolvedActionId,
          status: PendingActionUiStatus.cancelled,
        );
      }

      if (res.pendingAction != null) {
        _markTrackedActions(
          updatedPendingActions,
          status: PendingActionUiStatus.cancelled,
        );
        updatedPendingActions[res.assistantMessage.id] = TrackedPendingAction(
          action: res.pendingAction!,
          anchorMessageId: res.assistantMessage.id,
          status: PendingActionUiStatus.pending,
        );
      }

      final nextSummaryRequest = res.action?.isOpenSummaryPdf == true
          ? PendingSummarySheetRequest(
              messageId: res.assistantMessage.id,
              days: res.action!.days,
              note: res.action!.note,
            )
          : null;

      state = AsyncValue.data(
        current.copyWith(
          activeSessionId: res.sessionId,
          messages: updatedMessages,
          isSending: false,
          clearSendError: true,
          activeEmergency: nextEmergency,
          lastLocation: location ?? current.lastLocation,
          pendingActionsByMessageId: updatedPendingActions,
          pendingSummarySheetRequest: nextSummaryRequest,
        ),
      );
      ref.invalidate(chatSessionsProvider);
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      final kind = classifyChatSendError(e);
      if (kind == ChatSendErrorKind.rateLimited) {
        final until = nextDhakaMidnightUtc(now);
        _scheduleRateLimitReset(until, now);
        state = AsyncValue.data(
          current.copyWith(
            isSending: false,
            sendError: kind,
            rateLimitedUntilUtc: until,
          ),
        );
      } else {
        state = AsyncValue.data(
          current.copyWith(
            isSending: false,
            sendError: kind,
          ),
        );
      }
      return false;
    }
  }

  void _refreshDomainProviders() {
    ref.invalidate(medicineListProvider);
    ref.invalidate(todayDosesProvider);
    ref.invalidate(weeklyAdherenceProvider);
    ref.invalidate(healthSnapshotProvider);
    ref.invalidate(readingHistoryProvider);
    ref.invalidate(appointmentListProvider);
    ref.invalidate(chatSessionsProvider);
  }

  void _markTrackedActions(
    Map<String, TrackedPendingAction> map, {
    String? actionId,
    required PendingActionUiStatus status,
  }) {
    for (final entry in map.entries.toList()) {
      final matches = actionId != null && actionId.isNotEmpty
          ? entry.value.action.id == actionId
          : entry.value.status == PendingActionUiStatus.pending;
      if (matches && !entry.value.isTerminal) {
        map[entry.key] = entry.value.copyWith(
          status: status,
          clearErrorKind: true,
        );
      }
    }
  }

  TrackedPendingAction? _findTrackedAction(
    ChatViewState chatState,
    String actionId,
  ) {
    for (final entry in chatState.pendingActionsByMessageId.values) {
      if (entry.action.id == actionId) {
        return entry;
      }
    }
    return null;
  }

  void _updateTrackedAction(
    String anchorMessageId,
    TrackedPendingAction updated,
  ) {
    final current = state.value;
    if (current == null) return;
    final nextMap = Map<String, TrackedPendingAction>.from(
      current.pendingActionsByMessageId,
    );
    nextMap[anchorMessageId] = updated;
    state = AsyncValue.data(
      current.copyWith(pendingActionsByMessageId: nextMap),
    );
  }

  Future<void> confirmPendingAction(String actionId) async {
    final current = state.value;
    if (current == null) return;
    final tracked = _findTrackedAction(current, actionId);
    if (tracked == null || tracked.isTerminal || tracked.isBusy) return;

    _updateTrackedAction(
      tracked.anchorMessageId,
      tracked.copyWith(
        status: PendingActionUiStatus.confirming,
        clearErrorKind: true,
      ),
    );

    try {
      final res =
          await ref.read(chatRepositoryProvider).confirmAction(actionId);
      if (!ref.mounted) return;
      final latest = state.value;
      if (latest == null) return;

      final existingIds = latest.messages
          .map((m) => m.id)
          .where((id) => id.isNotEmpty)
          .toSet();
      final updatedMessages = List<ChatMessageModel>.from(latest.messages);
      if (res.assistantMessage.id.isEmpty ||
          existingIds.add(res.assistantMessage.id)) {
        updatedMessages.add(res.assistantMessage);
      }

      final resolution = mapSeverityToCard(
        severity: res.severity,
        metadata: res.assistantMessage.metadata,
        guardianNotified: res.guardianNotified,
        hasGuardians: res.hasGuardians,
      );
      final nextEmergency = (resolution.kind == SeverityCardKind.red ||
              resolution.kind == SeverityCardKind.selfHarm)
          ? resolution
          : latest.activeEmergency;

      final nextMap = Map<String, TrackedPendingAction>.from(
        latest.pendingActionsByMessageId,
      );
      nextMap[tracked.anchorMessageId] = tracked.copyWith(
        status: PendingActionUiStatus.confirmed,
        clearErrorKind: true,
      );

      state = AsyncValue.data(
        latest.copyWith(
          messages: updatedMessages,
          activeEmergency: nextEmergency,
          pendingActionsByMessageId: nextMap,
        ),
      );
      _refreshDomainProviders();
    } catch (e) {
      if (!ref.mounted) return;
      final code = _extractApiErrorCode(e);
      if (code == 'ACTION_EXPIRED') {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.expired,
            errorKind: PendingActionErrorKind.expired,
          ),
        );
      } else if (code == 'ACTION_ALREADY_DONE') {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.alreadyDone,
            errorKind: PendingActionErrorKind.alreadyDone,
          ),
        );
      } else {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.pending,
            errorKind: PendingActionErrorKind.failed,
          ),
        );
      }
    }
  }

  Future<void> cancelPendingAction(String actionId) async {
    final current = state.value;
    if (current == null) return;
    final tracked = _findTrackedAction(current, actionId);
    if (tracked == null || tracked.isTerminal || tracked.isBusy) return;

    _updateTrackedAction(
      tracked.anchorMessageId,
      tracked.copyWith(
        status: PendingActionUiStatus.cancelling,
        clearErrorKind: true,
      ),
    );

    try {
      final res = await ref.read(chatRepositoryProvider).cancelAction(actionId);
      if (!ref.mounted) return;
      final latest = state.value;
      if (latest == null) return;

      final existingIds = latest.messages
          .map((m) => m.id)
          .where((id) => id.isNotEmpty)
          .toSet();
      final updatedMessages = List<ChatMessageModel>.from(latest.messages);
      if (res.assistantMessage.id.isEmpty ||
          existingIds.add(res.assistantMessage.id)) {
        updatedMessages.add(res.assistantMessage);
      }

      final nextMap = Map<String, TrackedPendingAction>.from(
        latest.pendingActionsByMessageId,
      );
      nextMap[tracked.anchorMessageId] = tracked.copyWith(
        status: PendingActionUiStatus.cancelled,
        clearErrorKind: true,
      );

      state = AsyncValue.data(
        latest.copyWith(
          messages: updatedMessages,
          pendingActionsByMessageId: nextMap,
        ),
      );
      ref.invalidate(chatSessionsProvider);
    } catch (e) {
      if (!ref.mounted) return;
      final code = _extractApiErrorCode(e);
      if (code == 'ACTION_EXPIRED') {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.expired,
            errorKind: PendingActionErrorKind.expired,
          ),
        );
      } else if (code == 'ACTION_ALREADY_DONE') {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.alreadyDone,
            errorKind: PendingActionErrorKind.alreadyDone,
          ),
        );
      } else {
        _updateTrackedAction(
          tracked.anchorMessageId,
          tracked.copyWith(
            status: PendingActionUiStatus.pending,
            errorKind: PendingActionErrorKind.failed,
          ),
        );
      }
    }
  }

  Future<void> cancelPendingActionAfterEdit(String actionId) async {
    final current = state.value;
    if (current == null) return;
    final tracked = _findTrackedAction(current, actionId);
    if (tracked != null && !tracked.isTerminal) {
      _updateTrackedAction(
        tracked.anchorMessageId,
        tracked.copyWith(
          status: PendingActionUiStatus.cancelled,
          clearErrorKind: true,
        ),
      );
    }
    try {
      await ref.read(chatRepositoryProvider).cancelAction(actionId);
      if (ref.mounted) {
        ref.invalidate(chatSessionsProvider);
      }
    } catch (_) {
      // Saving through the normal REST API already succeeded; ignore cancel errors.
    }
  }

  void clearPendingSummarySheetRequest() {
    final current = state.value;
    if (current == null || current.pendingSummarySheetRequest == null) return;
    state = AsyncValue.data(
      current.copyWith(clearPendingSummarySheetRequest: true),
    );
  }

  void markPendingActionExpired(String actionId) {
    final current = state.value;
    if (current == null) return;
    final tracked = _findTrackedAction(current, actionId);
    if (tracked == null || tracked.isTerminal) return;
    _updateTrackedAction(
      tracked.anchorMessageId,
      tracked.copyWith(
        status: PendingActionUiStatus.expired,
        errorKind: PendingActionErrorKind.expired,
      ),
    );
  }
}

final chatProvider = AsyncNotifierProvider<ChatNotifier, ChatViewState>(
  () => ChatNotifier(),
  retry: (retryCount, error) => null,
);

class ChatSessionsState {
  final List<ChatSessionItemModel> sessions;
  final String? nextCursor;
  final bool isLoadingMore;
  final Object? loadMoreError;

  const ChatSessionsState({
    required this.sessions,
    this.nextCursor,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  bool get hasMore => nextCursor != null && nextCursor!.isNotEmpty;

  ChatSessionsState copyWith({
    List<ChatSessionItemModel>? sessions,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? isLoadingMore,
    Object? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return ChatSessionsState(
      sessions: sessions ?? this.sessions,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

class ChatSessionsNotifier extends AsyncNotifier<ChatSessionsState> {
  static const int pageLimit = 20;

  @override
  FutureOr<ChatSessionsState> build() async {
    final repo = ref.watch(chatRepositoryProvider);
    final res = await repo.getSessions(limit: pageLimit);
    return ChatSessionsState(
      sessions: res.sessions,
      nextCursor: res.nextCursor,
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(chatRepositoryProvider);
      final res = await repo.getSessions(limit: pageLimit);
      return ChatSessionsState(
        sessions: res.sessions,
        nextCursor: res.nextCursor,
      );
    });
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || !current.hasMore || current.isLoadingMore) {
      return;
    }

    state = AsyncValue.data(
      current.copyWith(isLoadingMore: true, clearLoadMoreError: true),
    );

    try {
      final repo = ref.read(chatRepositoryProvider);
      final res = await repo.getSessions(
        limit: pageLimit,
        cursor: current.nextCursor,
      );
      if (!ref.mounted) return;

      final existingIds = current.sessions.map((s) => s.id).toSet();
      final combined = List<ChatSessionItemModel>.from(current.sessions);
      for (final item in res.sessions) {
        if (item.id.isEmpty || existingIds.add(item.id)) {
          combined.add(item);
        }
      }

      state = AsyncValue.data(
        ChatSessionsState(
          sessions: combined,
          nextCursor: res.nextCursor,
          isLoadingMore: false,
          loadMoreError: null,
        ),
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AsyncValue.data(
        current.copyWith(
          isLoadingMore: false,
          loadMoreError: e,
        ),
      );
    }
  }
}

final chatSessionsProvider =
    AsyncNotifierProvider.autoDispose<ChatSessionsNotifier, ChatSessionsState>(
  () => ChatSessionsNotifier(),
  retry: (retryCount, error) => null,
);
