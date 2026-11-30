const int kMaxChatMessageLength = 1000;

class ChatMessageModel {
  final String id;
  final String role; // 'user' | 'assistant'
  final String content;
  final String createdAt;
  final String? language;
  final String? severity;
  final Map<String, dynamic> metadata;

  const ChatMessageModel({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.language,
    this.severity,
    this.metadata = const {},
  });

  bool get isUser => role == 'user';

  ChatMessageModel copyWith({
    String? severity,
    Map<String, dynamic>? metadata,
  }) {
    return ChatMessageModel(
      id: id,
      role: role,
      content: content,
      createdAt: createdAt,
      language: language,
      severity: severity ?? this.severity,
      metadata: metadata ?? this.metadata,
    );
  }

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: json['id']?.toString() ?? '',
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
      language: json['language']?.toString(),
      severity: json['severity']?.toString(),
      metadata: json['metadata'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(json['metadata'] as Map<String, dynamic>)
          : const {},
    );
  }
}

class SendMessageResponseModel {
  final String sessionId;
  final ChatMessageModel userMessage;
  final ChatMessageModel assistantMessage;
  final String severity;
  final String reasonCode;
  final bool showEmergencyActions;
  final bool suggestDoctor;
  final bool guardianNotified;
  final bool hasGuardians;

  const SendMessageResponseModel({
    required this.sessionId,
    required this.userMessage,
    required this.assistantMessage,
    this.severity = 'green',
    this.reasonCode = '',
    this.showEmergencyActions = false,
    this.suggestDoctor = false,
    this.guardianNotified = false,
    this.hasGuardians = false,
  });

  factory SendMessageResponseModel.fromJson(Map<String, dynamic> json) {
    final rawAssistant = ChatMessageModel.fromJson(
      json['assistant_message'] is Map<String, dynamic>
          ? json['assistant_message'] as Map<String, dynamic>
          : const {},
    );
    final severity =
        json['severity']?.toString() ?? rawAssistant.severity ?? 'green';
    final reasonCode = json['reason_code']?.toString() ??
        rawAssistant.metadata['reason_code']?.toString() ??
        '';

    final mergedMeta = Map<String, dynamic>.from(rawAssistant.metadata);
    if (reasonCode.isNotEmpty && !mergedMeta.containsKey('reason_code')) {
      mergedMeta['reason_code'] = reasonCode;
    }

    return SendMessageResponseModel(
      sessionId: json['session_id']?.toString() ?? '',
      userMessage: ChatMessageModel.fromJson(
        json['user_message'] is Map<String, dynamic>
            ? json['user_message'] as Map<String, dynamic>
            : const {},
      ),
      assistantMessage: rawAssistant.copyWith(
        severity: rawAssistant.severity ?? severity,
        metadata: mergedMeta,
      ),
      severity: severity,
      reasonCode: reasonCode,
      showEmergencyActions:
          json['show_emergency_actions'] as bool? ?? (severity == 'red'),
      suggestDoctor:
          json['suggest_doctor'] as bool? ?? (severity == 'yellow'),
      guardianNotified: json['guardian_notified'] as bool? ?? false,
      hasGuardians: json['has_guardians'] as bool? ?? false,
    );
  }
}

class ChatSessionItemModel {
  final String id;
  final String title;
  final String? lastSeverity;
  final int messageCount;
  final String? createdAt;
  final String updatedAt;

  const ChatSessionItemModel({
    required this.id,
    required this.title,
    this.lastSeverity,
    required this.messageCount,
    this.createdAt,
    required this.updatedAt,
  });

  factory ChatSessionItemModel.fromJson(Map<String, dynamic> json) {
    final rawCount = json['message_count'];
    final messageCount = rawCount is num
        ? rawCount.toInt()
        : int.tryParse(rawCount?.toString() ?? '') ?? 0;
    return ChatSessionItemModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      lastSeverity: json['last_severity']?.toString(),
      messageCount: messageCount,
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString() ?? '',
    );
  }
}

class ChatSessionListResponseModel {
  final List<ChatSessionItemModel> sessions;
  final String? nextCursor;

  const ChatSessionListResponseModel({
    required this.sessions,
    this.nextCursor,
  });

  factory ChatSessionListResponseModel.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'] as List<dynamic>? ?? const [];
    return ChatSessionListResponseModel(
      sessions: rawSessions
          .whereType<Map<String, dynamic>>()
          .map(ChatSessionItemModel.fromJson)
          .toList(),
      nextCursor: json['next_cursor']?.toString(),
    );
  }
}

class ChatMessageListResponseModel {
  final String sessionId;
  final List<ChatMessageModel> messages;
  final String? nextCursor;

  const ChatMessageListResponseModel({
    required this.sessionId,
    required this.messages,
    this.nextCursor,
  });

  factory ChatMessageListResponseModel.fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'] as List<dynamic>? ?? const [];
    return ChatMessageListResponseModel(
      sessionId: json['session_id']?.toString() ?? '',
      messages: rawMessages
          .whereType<Map<String, dynamic>>()
          .map(ChatMessageModel.fromJson)
          .toList(),
      nextCursor: json['next_cursor']?.toString(),
    );
  }
}
