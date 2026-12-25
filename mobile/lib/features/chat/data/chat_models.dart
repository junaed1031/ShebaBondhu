import 'package:sheba_bondhu/features/doctor/data/doctor_models.dart';

const int kMaxChatMessageLength = 1000;

class ChatActionModel {
  final String type;
  final int days;
  final String? note;

  const ChatActionModel({
    required this.type,
    this.days = 14,
    this.note,
  });

  bool get isOpenSummaryPdf => type == 'open_summary_pdf';

  static int _parseDays(dynamic raw) {
    final parsed = raw is int
        ? raw
        : (raw is num ? raw.toInt() : int.tryParse(raw?.toString().trim() ?? ''));
    if (parsed == 7 || parsed == 14 || parsed == 30) {
      return parsed!;
    }
    return 14;
  }

  static String? _cleanNote(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  factory ChatActionModel.fromJson(Map<String, dynamic> json) {
    return ChatActionModel(
      type: json['type']?.toString().trim() ?? '',
      days: _parseDays(json['days']),
      note: _cleanNote(json['note']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'days': days,
      if (note != null) 'note': note,
    };
  }
}

class ChatDoctorResultModel {
  final String id;
  final String name;
  final String? specialty;
  final String? specialtyId;
  final String? area;
  final String? city;
  final String? fee;
  final String? reason;

  const ChatDoctorResultModel({
    required this.id,
    required this.name,
    this.specialty,
    this.specialtyId,
    this.area,
    this.city,
    this.fee,
    this.reason,
  });

  PublicDoctorModel toPublicDoctorModel() {
    return PublicDoctorModel(
      id: id,
      name: name,
      specialty: specialtyId ?? specialty,
      specialtyName: specialty,
      area: area,
      city: city,
      consultationFee: fee,
    );
  }

  static String? _cleanOptional(dynamic raw) {
    final text = raw?.toString().trim();
    return (text != null && text.isNotEmpty) ? text : null;
  }

  factory ChatDoctorResultModel.fromJson(Map<String, dynamic> json) {
    return ChatDoctorResultModel(
      id: json['id']?.toString().trim() ?? '',
      name: json['name']?.toString().trim() ?? '',
      specialty: _cleanOptional(json['specialty']),
      specialtyId: _cleanOptional(json['specialty_id']),
      area: _cleanOptional(json['area']),
      city: _cleanOptional(json['city']),
      fee: _cleanOptional(json['fee']),
      reason: _cleanOptional(json['reason']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (specialty != null) 'specialty': specialty,
      if (specialtyId != null) 'specialty_id': specialtyId,
      if (area != null) 'area': area,
      if (city != null) 'city': city,
      if (fee != null) 'fee': fee,
      if (reason != null) 'reason': reason,
    };
  }
}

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

  String? get agent {
    final raw = metadata['agent']?.toString().trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  String? get suggestedAction {
    final raw = metadata['suggested_action']?.toString().trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  String? get reasonCode {
    final raw = metadata['reason_code']?.toString().trim();
    return (raw != null && raw.isNotEmpty) ? raw : null;
  }

  bool get isMedicineAgent => !isUser && agent == 'medicine';

  bool get suggestsOpenMedicineTab =>
      !isUser && suggestedAction == 'open_medicine_tab';

  bool get isInteractionAnswer {
    if (isUser) return false;
    final intent = metadata['intent']?.toString().trim().toLowerCase();
    final code = reasonCode?.toLowerCase();
    return intent == 'check_interactions' ||
        code == 'check_interactions' ||
        code == 'fast_path_check_interactions';
  }

  List<ChatDoctorResultModel> get doctorResults {
    if (isUser) return const [];
    final raw = metadata['doctor_results'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ChatDoctorResultModel.fromJson(Map<String, dynamic>.from(e)))
        .where((d) => d.id.isNotEmpty && d.name.isNotEmpty)
        .toList(growable: false);
  }

  List<ChatDoctorResultModel> get doctorSuggestions {
    if (isUser) return const [];
    final raw = metadata['doctor_suggestions'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ChatDoctorResultModel.fromJson(Map<String, dynamic>.from(e)))
        .where((d) => d.id.isNotEmpty && d.name.isNotEmpty)
        .toList(growable: false);
  }

  ChatActionModel? get chatAction {
    if (isUser) return null;
    final raw = metadata['action'];
    if (raw is! Map) return null;
    final action = ChatActionModel.fromJson(Map<String, dynamic>.from(raw));
    return action.type.isNotEmpty ? action : null;
  }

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

class PendingActionFieldModel {
  final String label;
  final String value;

  const PendingActionFieldModel({
    required this.label,
    required this.value,
  });

  factory PendingActionFieldModel.fromJson(Map<String, dynamic> json) {
    return PendingActionFieldModel(
      label: json['label']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
    );
  }
}

class PendingActionModel {
  final String id;
  final String title;
  final List<PendingActionFieldModel> fields;
  final List<String> warnings;
  final String expiresAt;
  final String? tool;

  const PendingActionModel({
    required this.id,
    required this.title,
    this.fields = const [],
    this.warnings = const [],
    required this.expiresAt,
    this.tool,
  });

  DateTime? get expiresAtUtc => DateTime.tryParse(expiresAt.trim())?.toUtc();

  bool get supportsEdit =>
      tool == 'add_medicine' ||
      tool == 'update_medicine' ||
      tool == 'record_reading';

  factory PendingActionModel.fromJson(
    Map<String, dynamic> json, {
    String? fallbackTool,
  }) {
    final rawFields = json['fields'] as List<dynamic>? ?? const [];
    final rawWarnings = json['warnings'] as List<dynamic>? ?? const [];
    final parsedTool = json['tool']?.toString().trim();
    final effectiveTool = (parsedTool != null && parsedTool.isNotEmpty)
        ? parsedTool
        : (fallbackTool != null && fallbackTool.trim().isNotEmpty
            ? fallbackTool.trim()
            : null);

    return PendingActionModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      fields: rawFields
          .whereType<Map<String, dynamic>>()
          .map(PendingActionFieldModel.fromJson)
          .toList(),
      warnings: rawWarnings
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList(),
      expiresAt: json['expires_at']?.toString() ?? '',
      tool: effectiveTool,
    );
  }
}

class ActionResultModel {
  final String message;
  final List<Map<String, dynamic>> items;

  const ActionResultModel({
    required this.message,
    this.items = const [],
  });

  factory ActionResultModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return ActionResultModel(
      message: json['message']?.toString() ?? '',
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
    );
  }
}

class ConfirmActionResponseModel {
  final String actionId;
  final String status;
  final String sessionId;
  final ActionResultModel result;
  final ChatMessageModel assistantMessage;
  final String severity;
  final bool showEmergencyActions;
  final bool guardianNotified;
  final bool hasGuardians;

  const ConfirmActionResponseModel({
    required this.actionId,
    required this.status,
    required this.sessionId,
    required this.result,
    required this.assistantMessage,
    this.severity = 'green',
    this.showEmergencyActions = false,
    this.guardianNotified = false,
    this.hasGuardians = false,
  });

  factory ConfirmActionResponseModel.fromJson(Map<String, dynamic> json) {
    final rawAssistant = ChatMessageModel.fromJson(
      json['assistant_message'] is Map<String, dynamic>
          ? json['assistant_message'] as Map<String, dynamic>
          : const {},
    );
    final severity =
        json['severity']?.toString() ?? rawAssistant.severity ?? 'green';
    return ConfirmActionResponseModel(
      actionId: json['action_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'confirmed',
      sessionId: json['session_id']?.toString() ?? '',
      result: ActionResultModel.fromJson(
        json['result'] is Map<String, dynamic>
            ? json['result'] as Map<String, dynamic>
            : const {},
      ),
      assistantMessage: rawAssistant.copyWith(
        severity: rawAssistant.severity ?? severity,
      ),
      severity: severity,
      showEmergencyActions:
          json['show_emergency_actions'] as bool? ?? (severity == 'red'),
      guardianNotified: json['guardian_notified'] as bool? ?? false,
      hasGuardians: json['has_guardians'] as bool? ?? false,
    );
  }
}

class CancelActionResponseModel {
  final String actionId;
  final String status;
  final String sessionId;
  final ChatMessageModel assistantMessage;

  const CancelActionResponseModel({
    required this.actionId,
    required this.status,
    required this.sessionId,
    required this.assistantMessage,
  });

  factory CancelActionResponseModel.fromJson(Map<String, dynamic> json) {
    return CancelActionResponseModel(
      actionId: json['action_id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'cancelled',
      sessionId: json['session_id']?.toString() ?? '',
      assistantMessage: ChatMessageModel.fromJson(
        json['assistant_message'] is Map<String, dynamic>
            ? json['assistant_message'] as Map<String, dynamic>
            : const {},
      ),
    );
  }
}

class SendMessageResponseModel {
  final String sessionId;
  final ChatMessageModel userMessage;
  final ChatMessageModel assistantMessage;
  final String severity;
  final String reasonCode;
  final String? agent;
  final String? suggestedAction;
  final bool showEmergencyActions;
  final bool suggestDoctor;
  final bool guardianNotified;
  final bool hasGuardians;
  final PendingActionModel? pendingAction;
  final List<ChatDoctorResultModel> doctorResults;
  final List<ChatDoctorResultModel> doctorSuggestions;
  final ChatActionModel? action;

  const SendMessageResponseModel({
    required this.sessionId,
    required this.userMessage,
    required this.assistantMessage,
    this.severity = 'green',
    this.reasonCode = '',
    this.agent,
    this.suggestedAction,
    this.showEmergencyActions = false,
    this.suggestDoctor = false,
    this.guardianNotified = false,
    this.hasGuardians = false,
    this.pendingAction,
    this.doctorResults = const [],
    this.doctorSuggestions = const [],
    this.action,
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
    final rawAgent = json['agent']?.toString().trim() ??
        rawAssistant.metadata['agent']?.toString().trim();
    final agent = (rawAgent != null && rawAgent.isNotEmpty) ? rawAgent : null;
    final rawSuggestedAction = json['suggested_action']?.toString().trim() ??
        rawAssistant.metadata['suggested_action']?.toString().trim();
    final suggestedAction =
        (rawSuggestedAction != null && rawSuggestedAction.isNotEmpty)
            ? rawSuggestedAction
            : null;

    final mergedMeta = Map<String, dynamic>.from(rawAssistant.metadata);
    if (reasonCode.isNotEmpty && !mergedMeta.containsKey('reason_code')) {
      mergedMeta['reason_code'] = reasonCode;
    }
    if (agent != null && !mergedMeta.containsKey('agent')) {
      mergedMeta['agent'] = agent;
    }
    if (suggestedAction != null &&
        !mergedMeta.containsKey('suggested_action')) {
      mergedMeta['suggested_action'] = suggestedAction;
    }

    final rawPending = json['pending_action'];
    final pendingAction = rawPending is Map<String, dynamic>
        ? PendingActionModel.fromJson(
            rawPending,
            fallbackTool: mergedMeta['pending_tool']?.toString(),
          )
        : null;

    final rawDoctorResults = json['doctor_results'];
    final List<ChatDoctorResultModel> parsedDoctorResults;
    if (rawDoctorResults is List) {
      parsedDoctorResults = rawDoctorResults
          .whereType<Map>()
          .map(
            (e) => ChatDoctorResultModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .where((d) => d.id.isNotEmpty && d.name.isNotEmpty)
          .toList(growable: false);
      if (parsedDoctorResults.isNotEmpty &&
          !mergedMeta.containsKey('doctor_results')) {
        mergedMeta['doctor_results'] =
            parsedDoctorResults.map((d) => d.toJson()).toList(growable: false);
      }
    } else {
      parsedDoctorResults = rawAssistant.doctorResults;
    }

    final rawDoctorSuggestions = json['doctor_suggestions'];
    final List<ChatDoctorResultModel> parsedDoctorSuggestions;
    if (rawDoctorSuggestions is List) {
      parsedDoctorSuggestions = rawDoctorSuggestions
          .whereType<Map>()
          .map(
            (e) => ChatDoctorResultModel.fromJson(Map<String, dynamic>.from(e)),
          )
          .where((d) => d.id.isNotEmpty && d.name.isNotEmpty)
          .toList(growable: false);
      if (parsedDoctorSuggestions.isNotEmpty &&
          !mergedMeta.containsKey('doctor_suggestions')) {
        mergedMeta['doctor_suggestions'] = parsedDoctorSuggestions
            .map((d) => d.toJson())
            .toList(growable: false);
      }
    } else {
      parsedDoctorSuggestions = rawAssistant.doctorSuggestions;
    }

    final rawAction = json['action'];
    final ChatActionModel? parsedAction;
    if (rawAction is Map) {
      final candidate =
          ChatActionModel.fromJson(Map<String, dynamic>.from(rawAction));
      parsedAction = candidate.type.isNotEmpty ? candidate : null;
      if (parsedAction != null && !mergedMeta.containsKey('action')) {
        mergedMeta['action'] = parsedAction.toJson();
      }
    } else {
      parsedAction = rawAssistant.chatAction;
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
      agent: agent,
      suggestedAction: suggestedAction,
      showEmergencyActions:
          json['show_emergency_actions'] as bool? ?? (severity == 'red'),
      suggestDoctor:
          json['suggest_doctor'] as bool? ?? (severity == 'yellow'),
      guardianNotified: json['guardian_notified'] as bool? ?? false,
      hasGuardians: json['has_guardians'] as bool? ?? false,
      pendingAction: pendingAction,
      doctorResults: parsedDoctorResults,
      doctorSuggestions: parsedDoctorSuggestions,
      action: parsedAction,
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
