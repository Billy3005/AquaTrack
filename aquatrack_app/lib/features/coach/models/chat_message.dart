import 'dart:math';

/// Types of chat messages in Coach conversations.
enum MessageType { text, suggestion, achievement, reminder, welcomeCard }

/// Quick reply option attached to a Coach response.
class QuickReply {
  final String id;
  final String text;
  final String? action;

  const QuickReply({required this.id, required this.text, this.action});

  Map<String, dynamic> toJson() {
    return {'id': id, 'text': text, 'action': action};
  }

  factory QuickReply.fromJson(Map<String, dynamic> json) {
    return QuickReply(
      id: (json['id'] ?? '').toString(),
      text: (json['text'] ?? '').toString(),
      action: json['action']?.toString(),
    );
  }
}

/// Chat message model for Coach conversations.
class ChatMessage {
  static final _random = Random();

  static String _generateId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final randomSuffix = _random.nextInt(9999);
    return '${timestamp}_$randomSuffix';
  }

  final String id;
  final String content;
  final bool isFromUser;
  final DateTime timestamp;
  final MessageType type;
  final List<QuickReply> quickReplies;
  final bool isTyping;
  final bool sendFailed;
  final String? failureMessage;

  const ChatMessage({
    required this.id,
    required this.content,
    required this.isFromUser,
    required this.timestamp,
    this.type = MessageType.text,
    this.quickReplies = const [],
    this.isTyping = false,
    this.sendFailed = false,
    this.failureMessage,
  });

  factory ChatMessage.user({
    String? id,
    required String content,
    DateTime? timestamp,
    bool sendFailed = false,
    String? failureMessage,
  }) {
    return ChatMessage(
      id: id ?? _generateId(),
      content: content,
      isFromUser: true,
      timestamp: timestamp ?? DateTime.now(),
      type: MessageType.text,
      sendFailed: sendFailed,
      failureMessage: failureMessage,
    );
  }

  factory ChatMessage.ai({
    String? id,
    required String content,
    MessageType type = MessageType.text,
    List<QuickReply> quickReplies = const [],
    DateTime? timestamp,
  }) {
    return ChatMessage(
      id: id ?? _generateId(),
      content: content,
      isFromUser: false,
      timestamp: timestamp ?? DateTime.now(),
      type: type,
      quickReplies: quickReplies,
    );
  }

  factory ChatMessage.typing() {
    return ChatMessage(
      id: 'typing',
      content: '',
      isFromUser: false,
      timestamp: DateTime.now(),
      isTyping: true,
    );
  }

  ChatMessage copyWith({
    String? id,
    String? content,
    bool? isFromUser,
    DateTime? timestamp,
    MessageType? type,
    List<QuickReply>? quickReplies,
    bool? isTyping,
    bool? sendFailed,
    String? failureMessage,
    bool clearFailure = false,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      content: content ?? this.content,
      isFromUser: isFromUser ?? this.isFromUser,
      timestamp: timestamp ?? this.timestamp,
      type: type ?? this.type,
      quickReplies: quickReplies ?? this.quickReplies,
      isTyping: isTyping ?? this.isTyping,
      sendFailed: sendFailed ?? this.sendFailed,
      failureMessage:
          clearFailure ? null : (failureMessage ?? this.failureMessage),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'content': content,
      'isFromUser': isFromUser,
      'timestamp': timestamp.toIso8601String(),
      'type': type.name,
      'quickReplies': quickReplies.map((qr) => qr.toJson()).toList(),
      'isTyping': isTyping,
      'sendFailed': sendFailed,
      'failureMessage': failureMessage,
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: (json['id'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      isFromUser: json['isFromUser'] as bool? ?? false,
      timestamp: DateTime.parse(json['timestamp'] as String),
      type: MessageType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => MessageType.text,
      ),
      quickReplies: (json['quickReplies'] as List<dynamic>?)
              ?.map((qr) => QuickReply.fromJson(qr as Map<String, dynamic>))
              .toList() ??
          [],
      isTyping: json['isTyping'] as bool? ?? false,
      sendFailed: json['sendFailed'] as bool? ?? false,
      failureMessage: json['failureMessage'] as String?,
    );
  }

  String get timeDisplay {
    final local = timestamp.isUtc ? timestamp.toLocal() : timestamp;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

/// Conversation state for Coach screen.
class ConversationState {
  final List<ChatMessage> messages;
  final String? sessionId;
  final bool isLoadingHistory;
  final bool isLoadingOlder;
  final bool isAiTyping;
  final bool hasMoreHistory;
  final int? nextHistoryPage;
  final String? loadError;
  final bool isOffline;
  final DateTime lastUpdated;

  const ConversationState({
    this.messages = const [],
    this.sessionId,
    this.isLoadingHistory = false,
    this.isLoadingOlder = false,
    this.isAiTyping = false,
    this.hasMoreHistory = false,
    this.nextHistoryPage,
    this.loadError,
    this.isOffline = false,
    required this.lastUpdated,
  });

  ConversationState copyWith({
    List<ChatMessage>? messages,
    String? sessionId,
    bool clearSessionId = false,
    bool? isLoadingHistory,
    bool? isLoadingOlder,
    bool? isAiTyping,
    bool? hasMoreHistory,
    int? nextHistoryPage,
    bool clearNextHistoryPage = false,
    String? loadError,
    bool clearLoadError = false,
    bool? isOffline,
    DateTime? lastUpdated,
  }) {
    return ConversationState(
      messages: messages ?? this.messages,
      sessionId: clearSessionId ? null : (sessionId ?? this.sessionId),
      isLoadingHistory: isLoadingHistory ?? this.isLoadingHistory,
      isLoadingOlder: isLoadingOlder ?? this.isLoadingOlder,
      isAiTyping: isAiTyping ?? this.isAiTyping,
      hasMoreHistory: hasMoreHistory ?? this.hasMoreHistory,
      nextHistoryPage: clearNextHistoryPage
          ? null
          : (nextHistoryPage ?? this.nextHistoryPage),
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      isOffline: isOffline ?? this.isOffline,
      lastUpdated: lastUpdated ?? DateTime.now(),
    );
  }

  bool get isEmptyConversation =>
      !isLoadingHistory && loadError == null && messages.isEmpty;
}
