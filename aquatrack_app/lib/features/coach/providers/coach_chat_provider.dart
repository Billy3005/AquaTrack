import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/hydration/drink_volume.dart';
import '../../../core/network/api_client.dart';
import '../../../core/repositories/coach_repository.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../auth/presentation/providers/auth_providers.dart';
import '../models/chat_message.dart';

/// Injectable [CoachRepository] provider for Coach screen and tests.
final coachRepositoryProvider = Provider<CoachRepository>((ref) {
  return CoachRepository();
});

/// Parsed client-side intent for a Coach quick reply per the server contract.
enum CoachQuickReplyKind {
  logWater,
  openStats,
  openReminders,
  openBody,
  sendMessage,
}

class CoachQuickReplyIntent {
  final CoachQuickReplyKind kind;
  final int? volumeMl;
  final String? text;

  const CoachQuickReplyIntent._({
    required this.kind,
    this.volumeMl,
    this.text,
  });

  const CoachQuickReplyIntent.logWater(int ml)
      : this._(kind: CoachQuickReplyKind.logWater, volumeMl: ml);

  const CoachQuickReplyIntent.openStats()
      : this._(kind: CoachQuickReplyKind.openStats);

  const CoachQuickReplyIntent.openReminders()
      : this._(kind: CoachQuickReplyKind.openReminders);

  const CoachQuickReplyIntent.openBody()
      : this._(kind: CoachQuickReplyKind.openBody);

  const CoachQuickReplyIntent.sendMessage(String text)
      : this._(kind: CoachQuickReplyKind.sendMessage, text: text);
}

final RegExp _kLogWaterActionPattern = RegExp(r'^log_water:(\d+)$');

/// Parses [QuickReply.action] according to the server-app Coach contract:
/// - `log_water:<ml>` -> log `<ml>` ml of water (source `coach`), no chat message
/// - `open_stats` / `open_reminders` / `open_body` -> navigate to that screen
/// - `null`, `log_water` without a positive number, or unknown -> send `text`
CoachQuickReplyIntent parseCoachQuickReplyAction(QuickReply reply) {
  final action = reply.action?.trim();
  if (action == null || action.isEmpty) {
    return CoachQuickReplyIntent.sendMessage(reply.text);
  }

  final logMatch = _kLogWaterActionPattern.firstMatch(action);
  if (logMatch != null) {
    final ml = int.tryParse(logMatch.group(1)!);
    if (ml != null && ml >= 1 && ml <= kMaxDrinkVolumeMl) {
      return CoachQuickReplyIntent.logWater(ml);
    }
    return CoachQuickReplyIntent.sendMessage(reply.text);
  }

  switch (action) {
    case 'open_stats':
      return const CoachQuickReplyIntent.openStats();
    case 'open_reminders':
      return const CoachQuickReplyIntent.openReminders();
    case 'open_body':
      return const CoachQuickReplyIntent.openBody();
    default:
      return CoachQuickReplyIntent.sendMessage(reply.text);
  }
}

/// User-scoped Coach conversation state provider.
///
/// Rebuilds whenever the signed-in user identity changes so signing out and
/// signing in as another account can never leak the first account's messages.
final coachChatNotifierProvider =
    StateNotifierProvider<CoachChatNotifier, ConversationState>((ref) {
  final authIdentity = ref.watch(
    authStateProvider.select(
      (s) => (isAuth: s.isAuthenticated, userId: s.currentUser?.id),
    ),
  );
  final repo = ref.watch(coachRepositoryProvider);
  return CoachChatNotifier(
    coachRepository: repo,
    isAuthenticated: authIdentity.isAuth,
  );
});

/// Coach Chat State Notifier.
class CoachChatNotifier extends StateNotifier<ConversationState> {
  static const int _pageSize = 50;

  final CoachRepository _coachRepository;
  final bool _isAuthenticated;
  bool _isSending = false;
  bool _isLoadingOlder = false;
  int _sessionGeneration = 0;

  CoachChatNotifier({
    required CoachRepository coachRepository,
    required bool isAuthenticated,
    bool autoLoad = true,
  })  : _coachRepository = coachRepository,
        _isAuthenticated = isAuthenticated,
        super(
          ConversationState(
            isLoadingHistory: isAuthenticated && autoLoad,
            lastUpdated: DateTime.now(),
          ),
        ) {
    if (_isAuthenticated && autoLoad) {
      unawaited(loadLatestSession());
    }
  }

  /// Fetch `GET /coach/conversation/sessions?limit=1`, continue the latest
  /// session if one exists, and load page 1 (newest 50 messages).
  Future<void> loadLatestSession() async {
    if (!_isAuthenticated || !mounted) return;
    final gen = _sessionGeneration;

    state = state.copyWith(
      isLoadingHistory: true,
      clearLoadError: true,
      isOffline: false,
    );

    try {
      final sessions = await _coachRepository.getConversationSessions(limit: 1);
      if (!mounted || gen != _sessionGeneration) return;

      if (sessions.isEmpty) {
        state = state.copyWith(
          messages: const [],
          clearSessionId: true,
          isLoadingHistory: false,
          hasMoreHistory: false,
          clearNextHistoryPage: true,
          clearLoadError: true,
          isOffline: false,
        );
        return;
      }

      final latestSessionId = sessions.first.sessionId;
      final history = await _coachRepository.getConversationHistory(
        sessionId: latestSessionId,
        page: 1,
        limit: _pageSize,
      );
      if (!mounted || gen != _sessionGeneration) return;

      state = state.copyWith(
        sessionId: latestSessionId,
        messages: history.messages,
        isLoadingHistory: false,
        hasMoreHistory: history.hasMore,
        nextHistoryPage: history.nextPage,
        clearLoadError: true,
        isOffline: false,
      );
    } catch (e) {
      if (!mounted || gen != _sessionGeneration) return;
      final offline = e is ApiException && e.statusCode == 0;
      state = state.copyWith(
        isLoadingHistory: false,
        isOffline: offline,
        loadError: _formatError(e,
            fallback: 'Không tải được cuộc trò chuyện lúc này.'),
      );
    }
  }

  /// Load older messages (page 2, 3, ...) when scrolling up.
  Future<void> loadOlderMessages() async {
    final sessionId = state.sessionId;
    final nextPage = state.nextHistoryPage;
    if (!mounted ||
        _isLoadingOlder ||
        sessionId == null ||
        !state.hasMoreHistory ||
        nextPage == null) {
      return;
    }

    _isLoadingOlder = true;
    final gen = _sessionGeneration;
    state = state.copyWith(isLoadingOlder: true);

    try {
      final page = await _coachRepository.getConversationHistory(
        sessionId: sessionId,
        page: nextPage,
        limit: _pageSize,
      );
      if (!mounted || gen != _sessionGeneration) return;

      final existingIds = state.messages.map((m) => m.id).toSet();
      final olderUnique =
          page.messages.where((m) => !existingIds.contains(m.id)).toList();

      state = state.copyWith(
        messages: <ChatMessage>[...olderUnique, ...state.messages],
        isLoadingOlder: false,
        hasMoreHistory: page.hasMore,
        nextHistoryPage: page.nextPage,
        clearNextHistoryPage: !page.hasMore,
      );
    } catch (_) {
      if (!mounted || gen != _sessionGeneration) return;
      state = state.copyWith(isLoadingOlder: false);
    } finally {
      _isLoadingOlder = false;
    }
  }

  /// While the conversation loads, its arrival would replace a new message.
  bool get canSend => !_isSending && !state.isLoadingHistory;

  /// Send a new user message. Double-taps while a send is already in flight
  /// are ignored so a single tap never sends twice.
  Future<void> sendMessage(String rawContent) async {
    final content = rawContent.trim();
    if (content.isEmpty || !mounted || !canSend) return;

    final pendingUserMsg = ChatMessage.user(content: content);
    state = state.copyWith(
      messages: <ChatMessage>[...state.messages, pendingUserMsg],
      isAiTyping: true,
      clearLoadError: true,
      isOffline: false,
    );

    await _transmitMessage(pendingUserMsg);
  }

  /// Retry a previously failed user message without creating a duplicate row.
  Future<void> retryMessage(String messageId) async {
    if (_isSending || !mounted) return;
    final idx = state.messages.indexWhere(
      (m) => m.id == messageId && m.isFromUser && m.sendFailed,
    );
    if (idx < 0) return;

    final retrying = state.messages[idx].copyWith(
      sendFailed: false,
      clearFailure: true,
    );
    final updated = List<ChatMessage>.from(state.messages)..[idx] = retrying;
    state = state.copyWith(
      messages: updated,
      isAiTyping: true,
      isOffline: false,
    );

    await _transmitMessage(retrying);
  }

  Future<void> _transmitMessage(ChatMessage pendingMsg) async {
    _isSending = true;
    final gen = _sessionGeneration;

    try {
      final result = await _coachRepository.sendMessage(
        content: pendingMsg.content,
        sessionId: state.sessionId,
      );
      if (!mounted || gen != _sessionGeneration) return;

      final nextMessages = <ChatMessage>[
        for (final m in state.messages)
          if (m.id == pendingMsg.id) result.userMessage else m,
        result.aiMessage,
      ];

      state = state.copyWith(
        sessionId: result.sessionId,
        messages: nextMessages,
        isAiTyping: false,
        isOffline: false,
      );
    } catch (e) {
      if (!mounted || gen != _sessionGeneration) return;

      final errorText = _formatError(
        e,
        fallback: 'Không gửi được tin nhắn. Bạn thử gửi lại nhé.',
      );
      final offline = e is ApiException && e.statusCode == 0;

      final nextMessages = <ChatMessage>[
        for (final m in state.messages)
          if (m.id == pendingMsg.id)
            m.copyWith(sendFailed: true, failureMessage: errorText)
          else
            m,
      ];

      // Keep the user's message marked failed with "Gửi lại"; NEVER add an
      // invented Coach reply.
      state = state.copyWith(
        messages: nextMessages,
        isAiTyping: false,
        isOffline: offline,
      );
    } finally {
      // A new conversation may already be sending its own message.
      if (gen == _sessionGeneration) _isSending = false;
    }
  }

  /// Start a brand-new conversation ("Cuộc trò chuyện mới").
  Future<void> startNewConversation() async {
    final previousSessionId = state.sessionId;
    clearConversation();
    if (previousSessionId != null && previousSessionId.isNotEmpty) {
      unawaited(
        _coachRepository
            .archiveConversationSession(previousSessionId)
            .catchError((_) {}),
      );
    }
  }

  /// Takes away a suggestion that has been acted on, so one drink is not logged
  /// twice.
  void removeQuickReply(String messageId, QuickReply reply) {
    state = state.copyWith(
      messages: [
        for (final m in state.messages)
          m.id == messageId
              ? m.copyWith(
                  quickReplies:
                      m.quickReplies.where((r) => r.id != reply.id).toList(),
                )
              : m,
      ],
    );
  }

  /// Clear current conversation immediately and reset to the first-open state.
  void clearConversation() {
    _sessionGeneration++;
    _isSending = false;
    _isLoadingOlder = false;
    state = ConversationState(
      messages: const [],
      isLoadingHistory: false,
      isLoadingOlder: false,
      isAiTyping: false,
      hasMoreHistory: false,
      lastUpdated: DateTime.now(),
    );
  }

  String _formatError(Object error, {required String fallback}) {
    if (error is ApiException && error.isRateLimited) {
      return formatRateLimitMessage(error.retryAfterSeconds);
    }
    return friendlyErrorMessage(error, fallback: fallback);
  }
}
