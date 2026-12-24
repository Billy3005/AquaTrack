import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Opens a sheet above the whole app, navigation bar included.
///
/// Dialogs open on the root navigator. A sheet on the tab navigator instead
/// loses the system Back button as soon as a dialog on top of it closes: Back
/// then leaves the app with the sheet still open.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierLabel: 'Đóng',
    builder: builder,
  );
}

/// Standard modal bottom sheet wrapper with 24 px top radius, drag handle,
/// safe bottom inset, and optional title.
class AppBottomSheetScaffold extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppBottomSheetScaffold({
    super.key,
    this.title,
    this.subtitle,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.sm,
      AppSpacing.lg,
      AppSpacing.lg,
    ),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.sheetTop,
        border: Border(
          top: BorderSide(color: AppColors.borderColor, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ExcludeSemantics(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.disabled,
                      borderRadius: AppRadius.pill,
                    ),
                  ),
                ),
              ),
              if (title != null) ...[
                const SizedBox(height: AppSpacing.md),
                Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    title!,
                    style: AppTextStyles.headlineSmall,
                    softWrap: true,
                  ),
                ),
              ],
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  subtitle!,
                  style: AppTextStyles.bodyMedium,
                  softWrap: true,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
