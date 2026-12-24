import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../shared/utils/friendly_error.dart';
import '../../shared/widgets/ui/ui.dart';
import '../home/providers/home_provider.dart';
import '../home/widgets/home_formatters.dart';
import '../profile/profile_screen_redesign.dart' show kProfileRemindersRoute;
import 'models/chat_message.dart';
import 'providers/coach_chat_provider.dart';

/// Coach screen ("Mực nước"): calm chat, readable bubbles, message box above
/// the keyboard, clear loading/offline/empty states, and real quick-reply
/// actions per the server contract.
class CoachScreenRedesign extends ConsumerStatefulWidget {
  final ValueChanged<String>? onNavigateRoute;

  const CoachScreenRedesign({super.key, this.onNavigateRoute});

  @override
  ConsumerState<CoachScreenRedesign> createState() =>
      _CoachScreenRedesignState();
}

class _CoachScreenRedesignState extends ConsumerState<CoachScreenRedesign> {
  static const List<QuickReply> _starterSuggestions = <QuickReply>[
    QuickReply(
      id: 'starter_today',
      text: 'Hôm nay mình uống ổn chưa?',
    ),
    QuickReply(
      id: 'starter_schedule',
      text: 'Gợi ý cách chia giờ uống nước',
    ),
    QuickReply(
      id: 'starter_coffee',
      text: 'Uống trà và cà phê có tính vào lượng nước không?',
    ),
  ];

  late final TextEditingController _textController;
  late final ScrollController _scrollController;
  bool _isLoggingWater = false;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _scrollController = ScrollController()..addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // The list grows upwards from the newest message, so offset 0 is the bottom
  // and older pages arrive above without moving what is being read.
  void _handleScroll() {
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      ref.read(coachChatNotifierProvider.notifier).loadOlderMessages();
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    if (AppMotion.reduceMotion(context)) {
      _scrollController.jumpTo(0);
    } else {
      _scrollController.animateTo(
        0,
        duration: AppMotion.standard,
        curve: AppMotion.standardCurve,
      );
    }
  }

  Future<void> _sendMessage(String text) async {
    final trimmed = text.trim();
    final notifier = ref.read(coachChatNotifierProvider.notifier);
    if (trimmed.isEmpty || !notifier.canSend) return;

    // A suggestion is sent as it is; it must not wipe what is being typed.
    if (_textController.text.trim() == trimmed) _textController.clear();
    _scrollToBottom();
    await notifier.sendMessage(trimmed);
  }

  Future<void> _handleQuickReply(QuickReply reply, {String? messageId}) async {
    HapticFeedback.lightImpact();
    final intent = parseCoachQuickReplyAction(reply);

    switch (intent.kind) {
      case CoachQuickReplyKind.logWater:
        final saved = await _logWaterFromQuickReply(intent.volumeMl!);
        if (saved && messageId != null) {
          ref
              .read(coachChatNotifierProvider.notifier)
              .removeQuickReply(messageId, reply);
        }
        break;
      case CoachQuickReplyKind.openStats:
        _navigate('/stats');
        break;
      case CoachQuickReplyKind.openReminders:
        _navigate(kProfileRemindersRoute);
        break;
      case CoachQuickReplyKind.openBody:
        _navigate('/body');
        break;
      case CoachQuickReplyKind.sendMessage:
        await _sendMessage(intent.text ?? reply.text);
        break;
    }
  }

  void _navigate(String route) {
    if (widget.onNavigateRoute != null) {
      widget.onNavigateRoute!(route);
      return;
    }
    context.go(route);
  }

  /// Whether the drink is saved, on the server or on this phone.
  Future<bool> _logWaterFromQuickReply(int ml) async {
    // Saving can take a few seconds; a second tap meanwhile is not a second
    // drink.
    if (_isLoggingWater) return false;
    _isLoggingWater = true;
    try {
      final outcome = await ref.read(homeNotifierProvider.notifier).logDrink(
            volumeMl: ml,
            liquidType: 'water',
            source: 'coach',
            awaitFirstAttempt: true,
          );
      if (!mounted) return false;

      if (outcome.status == DrinkLogResultStatus.refused) {
        AppSnackBar.showError(
          context,
          outcome.errorMessage ?? 'Không thể lưu lần uống này.',
        );
        return false;
      }

      final formatted = HomeFormatters.formatMl(ml);
      if (outcome.status == DrinkLogResultStatus.confirmed) {
        final msg = outcome.xpEarned > 0
            ? 'Đã ghi $formatted ml. +${outcome.xpEarned} XP'
            : 'Đã ghi $formatted ml.';
        AppSnackBar.showSuccess(context, msg);
      } else {
        AppSnackBar.showInfo(
          context,
          'Đã lưu trên máy. Sẽ gửi khi có mạng.',
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(
          context,
          friendlyErrorMessage(
            e,
            fallback: 'Không thể lưu lần uống này. Thử lại nhé.',
          ),
        );
      }
      return false;
    } finally {
      _isLoggingWater = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversationState = ref.watch(coachChatNotifierProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: AppScreenHeader(
                title: 'Coach',
                showBack: false,
                trailing: PopupMenuButton<String>(
                  tooltip: 'Tùy chọn',
                  color: AppColors.surfaceLight,
                  icon: const Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.textPrimary,
                  ),
                  onSelected: (value) {
                    if (value == 'new_chat') {
                      ref
                          .read(coachChatNotifierProvider.notifier)
                          .startNewConversation();
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      value: 'new_chat',
                      child: Text(
                        'Cuộc trò chuyện mới',
                        style: AppTextStyles.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                'Coach đưa ra gợi ý chung, không thay lời khuyên của bác sĩ.',
                style: AppTextStyles.labelSmall,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: _buildBody(conversationState),
            ),
            _buildComposer(
              isBusy: conversationState.isAiTyping ||
                  conversationState.isLoadingHistory,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ConversationState state) {
    if (state.isLoadingHistory) {
      return const _CoachLoadingView();
    }

    if (state.loadError != null && state.messages.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppErrorState(
            title: state.isOffline
                ? 'Đang ngoại tuyến'
                : 'Không tải được cuộc trò chuyện',
            message: state.isOffline
                ? 'Cần kết nối mạng để trò chuyện với Coach. Kiểm tra mạng rồi thử lại.'
                : state.loadError!,
            retryLabel: 'Thử lại',
            onRetry: () => ref
                .read(coachChatNotifierProvider.notifier)
                .loadLatestSession(),
          ),
        ),
      );
    }

    if (state.messages.isEmpty) {
      return _buildFirstOpenView();
    }

    final messages = state.messages;
    final typingRows = state.isAiTyping ? 1 : 0;

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      itemCount: typingRows + messages.length + (state.isLoadingOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < typingRows) return const _CoachTypingRow();

        final position = messages.length - 1 - (index - typingRows);
        if (position < 0) return const _OlderMessagesLoading();

        final message = messages[position];
        return _CoachMessageBubble(
          key: ValueKey(message.id),
          message: message,
          // Buttons under older answers are about a moment that has passed.
          showQuickReplies:
              position == messages.length - 1 && !state.isAiTyping,
          onQuickReplyTap: (reply) =>
              _handleQuickReply(reply, messageId: message.id),
          onRetry: message.sendFailed
              ? () => ref
                  .read(coachChatNotifierProvider.notifier)
                  .retryMessage(message.id)
              : null,
        );
      },
    );
  }

  Widget _buildFirstOpenView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSurface(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.water_drop_outlined,
                        size: 20,
                        color: AppColors.cyanLight,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const Text('Coach', style: AppTextStyles.titleLarge),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Coach xem lượng nước bạn đã uống hôm nay để gợi ý giờ uống phù hợp và trả lời thắc mắc về thói quen uống nước.',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final suggestion in _starterSuggestions)
                      AppPillChoice(
                        label: suggestion.text,
                        selected: false,
                        onTap: () => _handleQuickReply(suggestion),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer({required bool isBusy}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.dividerColor, width: 1),
        ),
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _textController,
        builder: (context, value, _) {
          final canSend = !isBusy && value.text.trim().isNotEmpty;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _textController,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: canSend ? _sendMessage : null,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Hỏi Coach về lượng nước hôm nay...',
                    hintStyle: AppTextStyles.bodyMedium,
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.surfaceAll,
                      borderSide: BorderSide(color: AppColors.borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: AppRadius.surfaceAll,
                      borderSide: BorderSide(color: AppColors.borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AppRadius.surfaceAll,
                      borderSide: BorderSide(color: AppColors.cyan, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Semantics(
                container: true,
                button: true,
                enabled: canSend,
                label: 'Gửi tin nhắn',
                child: Material(
                  color: canSend ? AppColors.cyan : AppColors.surfaceLight,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: canSend
                        ? () => _sendMessage(_textController.text)
                        : null,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: AppSpacing.minTouchTarget,
                      height: AppSpacing.minTouchTarget,
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 22,
                        color: canSend ? AppColors.onCyan : AppColors.disabled,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CoachMessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool showQuickReplies;
  final ValueChanged<QuickReply> onQuickReplyTap;
  final VoidCallback? onRetry;

  const _CoachMessageBubble({
    super.key,
    required this.message,
    required this.showQuickReplies,
    required this.onQuickReplyTap,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isFromUser;
    final maxWidth = MediaQuery.of(context).size.width * 0.80;

    final Color bgColor;
    final Color textColor;
    final Border? border;

    if (isUser && message.sendFailed) {
      bgColor = AppColors.errorSurface;
      textColor = AppColors.textPrimary;
      border = Border.all(color: AppColors.error);
    } else if (isUser) {
      bgColor = AppColors.cyan;
      textColor = AppColors.onCyan;
      border = null;
    } else {
      bgColor = AppColors.surface;
      textColor = AppColors.textPrimary;
      border = Border.all(color: AppColors.borderColor);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(maxWidth: maxWidth),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: AppRadius.surfaceAll,
              border: border,
            ),
            child: Text(
              message.content,
              style: AppTextStyles.bodyMedium.copyWith(color: textColor),
            ),
          ),
          if (message.sendFailed) ...[
            const SizedBox(height: AppSpacing.xs),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    message.failureMessage ?? 'Không gửi được tin nhắn.',
                    style: AppTextStyles.labelSmall.copyWith(
                      color: AppColors.error,
                    ),
                    textAlign: TextAlign.right,
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: AppSpacing.xxs),
                    AppButton.secondary(
                      label: 'Gửi lại',
                      icon: Icons.refresh_rounded,
                      onPressed: onRetry,
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (!isUser &&
              showQuickReplies &&
              message.quickReplies.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final reply in message.quickReplies)
                    AppPillChoice(
                      label: reply.text,
                      selected: false,
                      onTap: () => onQuickReplyTap(reply),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xxs),
          Text(
            message.timeDisplay,
            style: AppTextStyles.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _OlderMessagesLoading extends StatelessWidget {
  const _OlderMessagesLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: AppSpacing.md),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.cyan,
          ),
        ),
      ),
    );
  }
}

class _CoachTypingRow extends StatelessWidget {
  const _CoachTypingRow();

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotion(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Align(
        alignment: Alignment.centerLeft,
        child: AppSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!reduce) ...[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.cyanLight,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              const Text(
                'Coach đang trả lời...',
                style: AppTextStyles.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoachLoadingView extends StatelessWidget {
  const _CoachLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSkeleton(height: 64),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(height: 48),
          SizedBox(height: AppSpacing.md),
          AppSkeleton(height: 72),
        ],
      ),
    );
  }
}
