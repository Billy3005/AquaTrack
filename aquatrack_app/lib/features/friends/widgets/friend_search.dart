import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/utils/friendly_error.dart';
import '../../../shared/widgets/ui/ui.dart';
import '../../avatars/data/avatar_catalog.dart';
import '../../avatars/widgets/aqua_avatar.dart';
import '../models/friend_model.dart';
import '../providers/friends_provider.dart';

/// Full-screen friend search with debounced queries, double-tap protection on
/// sending requests, and accessible contrast on cyan and error surfaces.
class FriendSearch extends ConsumerStatefulWidget {
  const FriendSearch({super.key});

  @override
  ConsumerState<FriendSearch> createState() => _FriendSearchState();
}

class _FriendSearchState extends ConsumerState<FriendSearch> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<Friend> _searchResults = const [];
  bool _isSearching = false;
  String? _searchError;
  String _searchQuery = '';
  Timer? _debounceTimer;
  int _requestCounter = 0;

  final Set<String> _sendingIds = <String>{};
  final Set<String> _sentIds = <String>{};

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppScreenHeader(title: 'Thêm bạn'),
                  const SizedBox(height: AppSpacing.md),
                  _buildSearchField(),
                ],
              ),
            ),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      focusNode: _focusNode,
      autofocus: true,
      style: AppTextStyles.inputText,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Nhập tên hoặc tên tài khoản...',
        hintStyle: AppTextStyles.inputHint,
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.textSecondary,
        ),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                tooltip: 'Xóa từ khóa',
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textSecondary,
                ),
                onPressed: _clearSearch,
              )
            : null,
      ),
    );
  }

  Widget _buildBody() {
    if (_searchQuery.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: const [
          AppEmptyState(
            icon: Icons.person_search_rounded,
            title: 'Tìm kiếm bạn bè',
            message:
                'Nhập ít nhất 2 ký tự tên hoặc tài khoản để tìm và gửi lời mời kết bạn.',
          ),
        ],
      );
    }

    if (_searchQuery.length < 2) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: const [
          Text(
            'Nhập thêm ký tự để bắt đầu tìm kiếm.',
            style: AppTextStyles.bodyMedium,
          ),
        ],
      );
    }

    if (_isSearching) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: const [
          AppSkeleton(height: 76),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 76),
          SizedBox(height: AppSpacing.sm),
          AppSkeleton(height: 76),
        ],
      );
    }

    if (_searchError != null) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          AppErrorState(
            title: 'Không thể tìm kiếm',
            message: _searchError!,
            onRetry: () => _performSearch(_searchQuery),
          ),
        ],
      );
    }

    if (_searchResults.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          AppEmptyState(
            icon: Icons.person_off_outlined,
            title: 'Không tìm thấy người dùng',
            message:
                'Không có tài khoản nào khớp với "$_searchQuery". Hãy thử từ khóa khác.',
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.xs,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      itemCount: _searchResults.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) =>
          _buildUserSearchResult(_searchResults[index]),
    );
  }

  Widget _buildUserSearchResult(Friend user) {
    final isSending = _sendingIds.contains(user.id);
    final isSent = _sentIds.contains(user.id);

    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AvatarBubble(
                spec: _resolveAvatarSpec(user.avatarUrl),
                size: 44,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: AppTextStyles.titleMedium,
                      softWrap: true,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${user.username}',
                      style: AppTextStyles.labelMedium,
                      softWrap: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isSent)
            const AppButton.secondary(
              label: 'Đã gửi lời mời',
              icon: Icons.check_rounded,
              expand: true,
              onPressed: null,
            )
          else
            AppButton.primary(
              label: 'Kết bạn',
              icon: Icons.person_add_outlined,
              isLoading: isSending,
              expand: true,
              onPressed: isSending ? null : () => _sendFriendRequest(user),
            ),
        ],
      ),
    );
  }

  AquaAvatarSpec _resolveAvatarSpec(String? avatarUrl) {
    const prefix = '/avatars/';
    final id = (avatarUrl != null && avatarUrl.startsWith(prefix))
        ? avatarUrl.substring(prefix.length)
        : null;
    return avatarSpecOrDefault(id);
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim();
    if (query != _searchQuery) {
      setState(() {
        _searchQuery = query;
        _searchError = null;
      });

      _debounceTimer?.cancel();

      if (query.isNotEmpty && query.length >= 2) {
        _debounceTimer = Timer(const Duration(milliseconds: 300), () {
          if (mounted && query == _searchController.text.trim()) {
            _performSearch(query);
          }
        });
      } else {
        setState(() {
          _searchResults = const [];
          _isSearching = false;
        });
      }
    }
  }

  Future<void> _performSearch(String query) async {
    final currentRequestId = ++_requestCounter;
    setState(() {
      _isSearching = true;
      _searchError = null;
    });

    try {
      final notifier = ref.read(friendsNotifierProvider.notifier);
      final results = await notifier.searchFriends(query);
      if (mounted &&
          currentRequestId == _requestCounter &&
          query == _searchController.text.trim()) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted && currentRequestId == _requestCounter) {
        final msg = friendlyErrorMessage(
          e,
          fallback: 'Không thể tìm kiếm lúc này. Kiểm tra mạng và thử lại.',
        );
        setState(() {
          _searchResults = const [];
          _isSearching = false;
          _searchError = msg;
        });
        AppSnackBar.showError(context, msg);
      }
    }
  }

  Future<void> _sendFriendRequest(Friend user) async {
    if (_sendingIds.contains(user.id) || _sentIds.contains(user.id)) return;
    setState(() => _sendingIds.add(user.id));

    try {
      final notifier = ref.read(friendsNotifierProvider.notifier);
      final success = await notifier.sendFriendRequest(user.username);
      if (!mounted) return;
      setState(() {
        _sendingIds.remove(user.id);
        if (success) {
          _sentIds.add(user.id);
        }
      });

      if (success) {
        HapticFeedback.lightImpact();
        AppSnackBar.showSuccess(
          context,
          'Đã gửi lời mời kết bạn tới ${user.displayName}.',
        );
      } else {
        AppSnackBar.showError(
          context,
          'Chưa thể gửi lời mời kết bạn. Vui lòng thử lại.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _sendingIds.remove(user.id));
      AppSnackBar.showError(
        context,
        friendlyErrorMessage(
          e,
          fallback: 'Không thể gửi lời mời lúc này. Kiểm tra mạng và thử lại.',
        ),
      );
    }
  }

  void _clearSearch() {
    _debounceTimer?.cancel();
    _requestCounter++;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _searchResults = const [];
      _searchError = null;
      _isSearching = false;
    });
  }
}
