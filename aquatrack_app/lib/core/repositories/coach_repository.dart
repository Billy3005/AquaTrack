import '../../features/coach/models/chat_message.dart';
import '../network/api_client.dart';
import '../network/default_api_client.dart';
import '../utils/logger.dart';

/// Result returned when `POST /coach/conversation/send` succeeds.
class CoachSendResult {
  final String sessionId;
  final ChatMessage userMessage;
  final ChatMessage aiMessage;

  const CoachSendResult({
    required this.sessionId,
    required this.userMessage,
    required this.aiMessage,
  });
}

/// Paginated history page returned by `GET /coach/conversation/history`.
///
/// Server contract: page 1 returns the newest messages (in chronological order
/// within the page) with [hasMore] and [nextPage] for loading older pages.
class CoachHistoryPage {
  final String sessionId;
  final List<ChatMessage> messages;
  final bool hasMore;
  final int? nextPage;

  const CoachHistoryPage({
    required this.sessionId,
    required this.messages,
    required this.hasMore,
    this.nextPage,
  });
}

/// Repository for Coach conversation endpoints (`/coach/conversation/*`).
///
/// Never fabricates client-side hydration metrics or fake Coach error replies;
/// errors are thrown so the UI can mark the failed message and offer retry.
class CoachRepository {
  static const String _tag = 'CoachRepository';

  final ApiClient _apiService;

  CoachRepository({ApiClient? apiClient})
      : _apiService = apiClient ?? defaultApiClient;

  /// Send a user message to Coach. Sends no fabricated hydration context; the
  /// server reads authoritative user data itself. Rethrows all errors.
  Future<CoachSendResult> sendMessage({
    required String content,
    String? sessionId,
  }) async {
    AppLogger.info(_tag, 'Sending coach message');

    final response = await _apiService.post<Map<String, dynamic>>(
      '/coach/conversation/send',
      data: <String, dynamic>{
        'content': content,
        if (sessionId != null && sessionId.isNotEmpty) 'session_id': sessionId,
        'context': const <String, dynamic>{},
      },
      fromJson: (json) => Map<String, dynamic>.from(json as Map),
    );

    if (response.data == null) {
      throw const ApiException('Empty coach response', 500);
    }

    final parsed = ChatMessageResponse.fromJson(response.data!);
    return CoachSendResult(
      sessionId: parsed.sessionId,
      userMessage: _toChatMessage(parsed.userMessage),
      aiMessage: _toChatMessage(parsed.aiResponse),
    );
  }

  /// Fetch paginated conversation history for [sessionId]. Throws on error so
  /// the caller can distinguish offline/failure from an empty conversation.
  Future<CoachHistoryPage> getConversationHistory({
    required String sessionId,
    int page = 1,
    int limit = 50,
  }) async {
    final response = await _apiService.get<Map<String, dynamic>>(
      '/coach/conversation/history',
      queryParams: <String, dynamic>{
        'session_id': sessionId,
        'page': page,
        'limit': limit,
      },
      fromJson: (json) => Map<String, dynamic>.from(json as Map),
    );

    if (response.data == null) {
      throw const ApiException('Empty history response', 500);
    }

    final parsed = ConversationHistoryResponse.fromJson(response.data!);
    final messages = parsed.messages
        .where((m) => !m.isDeleted && m.messageType != 'system')
        .map(_toChatMessage)
        .toList();

    return CoachHistoryPage(
      sessionId: parsed.sessionId,
      messages: messages,
      hasMore: parsed.hasMore,
      nextPage: parsed.nextPage,
    );
  }

  /// Fetch the user's most recent conversation sessions. Throws on error.
  Future<List<ConversationSessionApi>> getConversationSessions({
    int skip = 0,
    int limit = 1,
  }) async {
    final response = await _apiService.get<Map<String, dynamic>>(
      '/coach/conversation/sessions',
      queryParams: <String, dynamic>{'skip': skip, 'limit': limit},
      fromJson: (json) => Map<String, dynamic>.from(json as Map),
    );

    if (response.data == null) {
      throw const ApiException('Empty sessions response', 500);
    }

    final parsed = ConversationSessionListResponse.fromJson(response.data!);
    return parsed.sessions;
  }

  /// Archive a conversation session (best-effort when starting a new chat).
  Future<void> archiveConversationSession(String sessionId) async {
    await _apiService.delete<Map<String, dynamic>>(
      '/coach/conversation/sessions/$sessionId',
      fromJson: (json) => Map<String, dynamic>.from(json as Map),
    );
  }

  static ChatMessage _toChatMessage(ConversationMessage msg) {
    final isUser = msg.messageType == 'user';
    final replies = (msg.quickReplies ?? const <QuickReplyApi>[])
        .map((qr) => QuickReply(id: qr.id, text: qr.text, action: qr.action))
        .toList();

    return ChatMessage(
      id: msg.messageId.isNotEmpty ? msg.messageId : 'msg_${msg.id}',
      content: msg.content,
      isFromUser: isUser,
      timestamp: msg.createdAt,
      type: _parseMessageType(msg.aiMessageType),
      quickReplies: isUser ? const [] : replies,
    );
  }

  static MessageType _parseMessageType(String? aiMessageType) {
    switch (aiMessageType) {
      case 'welcomeCard':
        return MessageType.welcomeCard;
      case 'suggestion':
        return MessageType.suggestion;
      case 'achievement':
        return MessageType.achievement;
      case 'reminder':
        return MessageType.reminder;
      default:
        return MessageType.text;
    }
  }
}

/// Chat message response model matching backend `ChatMessageResponse`.
class ChatMessageResponse {
  final String messageId;
  final String sessionId;
  final ConversationMessage userMessage;
  final ConversationMessage aiResponse;

  const ChatMessageResponse({
    required this.messageId,
    required this.sessionId,
    required this.userMessage,
    required this.aiResponse,
  });

  factory ChatMessageResponse.fromJson(Map<String, dynamic> json) {
    return ChatMessageResponse(
      messageId: (json['message_id'] ?? '').toString(),
      sessionId: (json['session_id'] ?? '').toString(),
      userMessage: ConversationMessage.fromJson(
        Map<String, dynamic>.from(json['user_message'] as Map? ?? const {}),
      ),
      aiResponse: ConversationMessage.fromJson(
        Map<String, dynamic>.from(json['ai_response'] as Map? ?? const {}),
      ),
    );
  }
}

/// Individual conversation message matching backend `MessageResponse`.
class ConversationMessage {
  final int id;
  final String messageId;
  final String sessionId;
  final String content;
  final String messageType;
  final String? aiMessageType;
  final List<QuickReplyApi>? quickReplies;
  final DateTime createdAt;
  final bool isDeleted;

  const ConversationMessage({
    required this.id,
    required this.messageId,
    required this.sessionId,
    required this.content,
    required this.messageType,
    this.aiMessageType,
    this.quickReplies,
    required this.createdAt,
    required this.isDeleted,
  });

  factory ConversationMessage.fromJson(Map<String, dynamic> json) {
    final quickRepliesJson = json['quick_replies'] as List<dynamic>?;
    List<QuickReplyApi>? quickReplies;

    if (quickRepliesJson != null) {
      quickReplies = quickRepliesJson
          .whereType<Map>()
          .map((qr) => QuickReplyApi.fromJson(Map<String, dynamic>.from(qr)))
          .toList();
    }

    return ConversationMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      messageId: (json['message_id'] ?? '').toString(),
      sessionId: (json['session_id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      messageType: (json['message_type'] ?? 'user').toString(),
      aiMessageType: json['ai_message_type']?.toString(),
      quickReplies: quickReplies,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
      isDeleted: json['is_deleted'] as bool? ?? false,
    );
  }
}

/// API Quick reply model matching backend `QuickReplySchema`.
class QuickReplyApi {
  final String id;
  final String text;
  final String? action;

  const QuickReplyApi({required this.id, required this.text, this.action});

  factory QuickReplyApi.fromJson(Map<String, dynamic> json) {
    return QuickReplyApi(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? '').toString(),
      action: json['action']?.toString(),
    );
  }
}

/// Conversation history response matching backend `ConversationHistoryResponse`.
class ConversationHistoryResponse {
  final String sessionId;
  final int totalMessages;
  final List<ConversationMessage> messages;
  final bool hasMore;
  final int? nextPage;

  const ConversationHistoryResponse({
    required this.sessionId,
    required this.totalMessages,
    required this.messages,
    required this.hasMore,
    this.nextPage,
  });

  factory ConversationHistoryResponse.fromJson(Map<String, dynamic> json) {
    final messagesJson = json['messages'] as List<dynamic>? ?? const [];

    return ConversationHistoryResponse(
      sessionId: (json['session_id'] ?? '').toString(),
      totalMessages: (json['total_messages'] as num?)?.toInt() ?? 0,
      messages: messagesJson
          .whereType<Map>()
          .map((msg) =>
              ConversationMessage.fromJson(Map<String, dynamic>.from(msg)))
          .toList(),
      hasMore: json['has_more'] as bool? ?? false,
      nextPage: (json['next_page'] as num?)?.toInt(),
    );
  }
}

/// Conversation sessions list response matching backend
/// `ConversationSessionListResponse`.
class ConversationSessionListResponse {
  final List<ConversationSessionApi> sessions;
  final int totalCount;

  const ConversationSessionListResponse({
    required this.sessions,
    required this.totalCount,
  });

  factory ConversationSessionListResponse.fromJson(Map<String, dynamic> json) {
    final sessionsJson = json['sessions'] as List<dynamic>? ?? const [];

    return ConversationSessionListResponse(
      sessions: sessionsJson
          .whereType<Map>()
          .map((s) =>
              ConversationSessionApi.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
      totalCount: (json['total_count'] as num?)?.toInt() ?? 0,
    );
  }
}

/// API Conversation session model matching backend
/// `ConversationSessionResponse`.
class ConversationSessionApi {
  final int id;
  final String sessionId;
  final String userId;
  final String? title;
  final int totalMessages;
  final DateTime lastMessageAt;
  final bool isActive;
  final bool isArchived;
  final DateTime createdAt;

  const ConversationSessionApi({
    required this.id,
    required this.sessionId,
    required this.userId,
    this.title,
    required this.totalMessages,
    required this.lastMessageAt,
    required this.isActive,
    required this.isArchived,
    required this.createdAt,
  });

  factory ConversationSessionApi.fromJson(Map<String, dynamic> json) {
    return ConversationSessionApi(
      id: (json['id'] as num?)?.toInt() ?? 0,
      sessionId: (json['session_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      title: json['title']?.toString(),
      totalMessages: (json['total_messages'] as num?)?.toInt() ?? 0,
      lastMessageAt: json['last_message_at'] != null
          ? DateTime.parse(json['last_message_at'].toString())
          : DateTime.now(),
      isActive: json['is_active'] as bool? ?? true,
      isArchived: json['is_archived'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : DateTime.now(),
    );
  }
}
