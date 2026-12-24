import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Runs [onBack] instead of leaving the app when the system Back button is
/// pressed on the first screen of a stack.
///
/// A plain [PopScope] is not enough there: go_router 13 only asks it when there
/// is a screen underneath. It is still needed, because it is what makes Android
/// send Back to the app at all.
class AppBackScope extends StatelessWidget {
  /// False lets Back do what it normally does.
  final bool enabled;
  final VoidCallback onBack;
  final Widget child;

  const AppBackScope({
    super.key,
    required this.enabled,
    required this.onBack,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    return PopScope(
      canPop: !enabled,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: router == null
          ? child
          : BackButtonListener(
              onBackButtonPressed: () async {
                // Something is open on top: let Back close that first.
                if (!enabled || router.canPop()) return false;
                onBack();
                return true;
              },
              child: child,
            ),
    );
  }
}
