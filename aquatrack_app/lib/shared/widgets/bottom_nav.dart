import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/providers/user_stats_provider.dart';
import '../../features/level/providers/level_data_provider.dart';
import '../../features/level/providers/level_provider.dart';
import '../../features/level/widgets/level_up_overlay.dart';
import '../../features/onboarding/walkthrough_overlay.dart';
import '../../features/onboarding/walkthrough_targets.dart';
import '../../features/reminders/providers/reminder_provider.dart';
import 'ui/ui.dart';

/// The page of one tab.
///
/// The key matters: without it Flutter reuses one page for every tab, and a
/// screen opened on top of a tab stays there when another tab is tapped.
Page<void> tabPage(GoRouterState state, Widget child) =>
    NoTransitionPage<void>(key: state.pageKey, child: child);

/// Bottom Navigation Wrapper.
///
/// Five primary tabs match the app's primary routes; secondary destinations
/// (Thống kê, Cấp độ) live behind the "Thêm" sheet. Every tab sits inside an
/// [Expanded] cell with a minimum 48 dp touch target, outlined/filled icon
/// contrast, semantic selected state, and clean [SafeArea] handling for both
/// gesture navigation and 3-button navigation bars.
///
/// As the shell wrapping every authenticated screen, it also hosts the single
/// level-up listener: when [levelNotifierProvider] reports a level increase
/// (from a water log or an achievement claim), it shows [LevelUpOverlayHost]
/// once.
class BottomNavigationWrapper extends ConsumerStatefulWidget {
  final Widget child;

  const BottomNavigationWrapper({super.key, required this.child});

  static const tabs = [
    (
      icon: Icons.water_drop,
      outlinedIcon: Icons.water_drop_outlined,
      label: 'Nước',
      route: '/',
    ),
    (
      icon: Icons.chat_bubble,
      outlinedIcon: Icons.chat_bubble_outline,
      label: 'Coach',
      route: '/coach',
    ),
    (
      icon: Icons.flag,
      outlinedIcon: Icons.flag_outlined,
      label: 'Nhiệm vụ',
      route: '/missions',
    ),
    (
      icon: Icons.people,
      outlinedIcon: Icons.people_outline,
      label: 'Bạn bè',
      route: '/friends',
    ),
    (
      icon: Icons.person,
      outlinedIcon: Icons.person_outline,
      label: 'Hồ sơ',
      route: '/profile',
    ),
  ];

  /// Destinations reachable via the "Thêm" sheet.
  static const moreRoutes = [
    (
      icon: Icons.show_chart,
      outlinedIcon: Icons.show_chart,
      label: 'Thống kê',
      route: '/stats',
    ),
    (
      icon: Icons.emoji_events,
      outlinedIcon: Icons.emoji_events_outlined,
      label: 'Cấp độ',
      route: '/level',
    ),
    (
      icon: Icons.accessibility_new_rounded,
      outlinedIcon: Icons.accessibility_new_rounded,
      label: 'Nước trong cơ thể',
      route: '/body',
    ),
  ];

  @override
  ConsumerState<BottomNavigationWrapper> createState() =>
      _BottomNavigationWrapperState();
}

class _BottomNavigationWrapperState
    extends ConsumerState<BottomNavigationWrapper> {
  static const tabs = BottomNavigationWrapper.tabs;
  static const moreRoutes = BottomNavigationWrapper.moreRoutes;

  /// Parallel to [tabs] — the spotlight target for each tab.
  static final _tabKeys = [
    null,
    WalkthroughTargets.coach,
    WalkthroughTargets.missions,
    WalkthroughTargets.friends,
    WalkthroughTargets.profile,
  ];

  @override
  void initState() {
    super.initState();
    // Puts the reminders back if an update or the system dropped them. Never
    // asks for permission here.
    ref.read(reminderProvider);
    // The shell mounts once per session, so this runs once. Deferred to after
    // the frame because the tour measures the tabs it points at, and only
    // fired on Home so the first thing a new user sees is not an overlay on
    // top of a screen they navigated to themselves.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WalkthroughHost.maybeShow(
        context,
        ref,
        // Still on Home with nothing opened on top of it.
        isWanted: () =>
            GoRouterState.of(context).uri.path == '/' &&
            (ModalRoute.of(context)?.isCurrent ?? true),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // Single place every XP source funnels through -> one celebration trigger.
    ref.listen(levelNotifierProvider, (prev, next) {
      final event = next.valueOrNull?.pendingLevelUp;
      if (event == null) return;
      // Clear immediately so a rebuild can't double-show the same event.
      ref.read(levelNotifierProvider.notifier).clearLevelUp();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        LevelUpOverlayHost.show(
          context,
          fromLevel: event.fromLevel,
          toLevel: event.toLevel,
          currentXp: event.currentXp,
          xpForNextLevel: event.xpForNextLevel,
          coinsAwarded: event.coinsAwarded,
          rankName: event.rankName,
          // On close, re-read the persisted level from the backend so the XP
          // bar settles on the authoritative value (matches logout/login).
          onClosed: () {
            ref.read(levelNotifierProvider.notifier).reloadFromApi();
            ref.invalidate(userStatsProvider);
            ref.invalidate(levelDataProvider);
          },
        );
      });
    });

    final String location = GoRouterState.of(context).uri.path;

    int selectedIndex = 0;
    for (int i = 0; i < tabs.length; i++) {
      if (location == tabs[i].route) {
        selectedIndex = i;
        break;
      }
    }
    // Highlight "Thêm" when a sheet destination is active.
    final onMoreRoute = moreRoutes.any((t) => t.route == location);

    return AppBackScope(
      // Back on another tab returns to Home; only Home leaves the app.
      enabled: location != '/',
      onBack: () => context.go('/'),
      child: Scaffold(
        // The tab navigator reports "nothing to pop" on every tab change, which
        // would hand Back over to Android although this screen wants it.
        body: NotificationListener<NavigationNotification>(
          onNotification: (notification) =>
              location != '/' && !notification.canHandlePop,
          child: widget.child,
        ),
        bottomNavigationBar: WafubiBottomNavBar(
          selectedIndex: selectedIndex,
          onMoreRoute: onMoreRoute,
          tabKeys: _tabKeys,
          onSelectTab: (route) {
            HapticFeedback.lightImpact();
            context.go(route);
          },
          onOpenMore: () {
            HapticFeedback.lightImpact();
            _showMoreSheet(context, location);
          },
        ),
      ),
    );
  }

  /// Bottom sheet listing the secondary destinations (Thống kê, Cấp độ).
  void _showMoreSheet(BuildContext context, String currentLocation) {
    showAppBottomSheet<void>(
      context: context,
      builder: (sheetContext) => AppBottomSheetScaffold(
        title: 'Xem thêm',
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (int i = 0; i < moreRoutes.length; i++)
              AppListRow(
                leading: Icon(
                  currentLocation == moreRoutes[i].route
                      ? moreRoutes[i].icon
                      : moreRoutes[i].outlinedIcon,
                  color: currentLocation == moreRoutes[i].route
                      ? AppColors.cyan
                      : AppColors.textSecondary,
                  size: 22,
                ),
                title: moreRoutes[i].label,
                trailing: currentLocation == moreRoutes[i].route
                    ? const Icon(
                        Icons.check_rounded,
                        color: AppColors.cyan,
                        size: 20,
                      )
                    : const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                showDivider: i < moreRoutes.length - 1,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  HapticFeedback.lightImpact();
                  context.go(moreRoutes[i].route);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Reusable bottom navigation bar widget rendered by [BottomNavigationWrapper]
/// and testable directly across screen sizes, insets, and text scales.
class WafubiBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final bool onMoreRoute;
  final List<Key?> tabKeys;
  final ValueChanged<String> onSelectTab;
  final VoidCallback onOpenMore;

  const WafubiBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onMoreRoute,
    required this.tabKeys,
    required this.onSelectTab,
    required this.onOpenMore,
  });

  @override
  Widget build(BuildContext context) {
    const tabs = BottomNavigationWrapper.tabs;
    final width = MediaQuery.sizeOf(context).width;
    // Uniform scale cap across ALL tabs together so labels stay the exact same
    // size on every tab (1.15 on 380+ dp phones, 1.0 on narrow 320-360 dp
    // screens so "Nhiệm vụ" fits completely without clipping).
    final maxNavScale = width < 380 ? 1.0 : 1.15;
    final tightTracking = width < 380 ? -0.35 : -0.1;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxNavScale,
      child: Material(
        color: AppColors.navBarBackground,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: AppColors.dividerColor, width: 1),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 0,
                vertical: 6,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (int index = 0; index < tabs.length; index++)
                    Expanded(
                      child: _NavItem(
                        key: index < tabKeys.length ? tabKeys[index] : null,
                        icon: tabs[index].icon,
                        outlinedIcon: tabs[index].outlinedIcon,
                        label: tabs[index].label,
                        isSelected: selectedIndex == index && !onMoreRoute,
                        letterSpacing: tightTracking,
                        onTap: () => onSelectTab(tabs[index].route),
                      ),
                    ),
                  Expanded(
                    child: _NavItem(
                      key: WalkthroughTargets.more,
                      icon: Icons.more_horiz_rounded,
                      outlinedIcon: Icons.more_horiz_rounded,
                      label: 'Thêm',
                      isSelected: onMoreRoute,
                      letterSpacing: tightTracking,
                      onTap: onOpenMore,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Individual bottom navigation item with outline/filled icon swap, 48 dp
/// minimum touch target, visible focus state, and selected semantics.
class _NavItem extends StatefulWidget {
  final IconData icon;
  final IconData outlinedIcon;
  final String label;
  final bool isSelected;
  final double letterSpacing;
  final VoidCallback onTap;

  const _NavItem({
    super.key,
    required this.icon,
    required this.outlinedIcon,
    required this.label,
    required this.isSelected,
    this.letterSpacing = 0.0,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final color =
        widget.isSelected ? AppColors.navIconActive : AppColors.navIconInactive;
    final displayIcon = widget.isSelected ? widget.icon : widget.outlinedIcon;

    return Semantics(
      container: true,
      button: true,
      selected: widget.isSelected,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.surfaceAll,
            side: _focused
                ? const BorderSide(color: AppColors.cyanLight, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: AppRadius.surfaceAll,
            focusColor: AppColors.cyanLight.withValues(alpha: 0.14),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: AppMotion.resolve(context, AppMotion.fast),
                    curve: AppMotion.standardCurve,
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.isSelected ? 10 : 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: widget.isSelected
                          ? AppColors.surfaceLight
                          : Colors.transparent,
                      borderRadius: AppRadius.pill,
                    ),
                    child: Icon(displayIcon, color: color, size: 22),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.navLabel.copyWith(
                      color: color,
                      letterSpacing: widget.letterSpacing,
                      fontWeight:
                          widget.isSelected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
