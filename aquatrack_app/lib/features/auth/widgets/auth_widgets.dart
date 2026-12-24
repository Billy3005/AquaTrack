import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/brand/wafubi_mark.dart';
import '../../../shared/widgets/brand/water_backdrop.dart';
import '../../../shared/widgets/ui/ui.dart';

/// Shared building blocks for the auth screens (Login / Register / Reset).

/// Max form width on tablets; phones are unaffected.
const double _kAuthMaxWidth = 460;

// ── Scaffold ─────────────────────────────────────────────────────────────────

/// One scrolling page: hero and form move together, so the form keeps the
/// whole screen when the keyboard is open.
class AuthScaffold extends StatelessWidget {
  final Widget hero;
  final List<Widget> children;

  const AuthScaffold({super.key, required this.hero, required this.children});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            children: [
              hero,
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _kAuthMaxWidth),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.xl + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────────

/// Waterline header: the Wafubi mark floats on the surface and the title sits
/// just below it. The water rises once when the screen opens, then stays still.
class AuthHero extends StatefulWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onBack;

  const AuthHero({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
  });

  @override
  State<AuthHero> createState() => _AuthHeroState();
}

class _AuthHeroState extends State<AuthHero>
    with SingleTickerProviderStateMixin {
  static const double _surfaceBelowSafeArea = 92;
  static const double _markSize = 84;
  static const double _riseFrom = 56;

  late final AnimationController _rise = AnimationController(
    vsync: this,
    duration: AppMotion.waterRise,
  );
  late final Animation<double> _curve =
      CurvedAnimation(parent: _rise, curve: AppMotion.waterCurve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_rise.status != AnimationStatus.dismissed) return;
    AppMotion.reduceMotion(context) ? _rise.value = 1 : _rise.forward();
  }

  @override
  void dispose() {
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surfaceY = MediaQuery.paddingOf(context).top + _surfaceBelowSafeArea;

    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final offset = (1 - _curve.value) * _riseFrom;
        return CustomPaint(
          painter: WaterBackdropPainter(surfaceY: surfaceY + offset),
          child: Stack(
            children: [
              Positioned(
                right: AppSpacing.xl,
                // Rests two thirds above the surface.
                top: surfaceY - _markSize * 0.66 + offset,
                child: const WafubiMark(size: _markSize),
              ),
              child!,
            ],
          ),
        );
      },
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kAuthMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: surfaceY,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      0,
                      _markSize + AppSpacing.xxl,
                      AppSpacing.md,
                    ),
                    child: widget.onBack == null
                        ? const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Wafubi',
                              style: AppTextStyles.displaySmall,
                            ),
                          )
                        : IconButton.filled(
                            onPressed: widget.onBack,
                            tooltip: 'Quay lại',
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.surface,
                              foregroundColor: AppColors.textPrimary,
                              minimumSize: const Size.square(
                                AppSpacing.minTouchTarget,
                              ),
                            ),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xxl + AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      child: Text(
                        widget.title,
                        style: AppTextStyles.displayMedium,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      widget.subtitle,
                      style: AppTextStyles.bodyLarge.copyWith(
                        color: AppColors.cyanLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Text fields ──────────────────────────────────────────────────────────────

class AuthTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? placeholder;
  final String? helper;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool obscureText;
  final Widget? suffix;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final VoidCallback? onSubmitted;
  final bool autofocus;

  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder,
    this.helper,
    this.validator,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.obscureText = false,
    this.suffix,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.onSubmitted,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The field below carries the same label for screen readers.
          ExcludeSemantics(
            child: Text(
              label,
              style: AppTextStyles.inputLabel.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            label: label,
            child: TextFormField(
              controller: controller,
              keyboardType: keyboardType,
              textCapitalization: textCapitalization,
              inputFormatters: inputFormatters,
              obscureText: obscureText,
              autocorrect: false,
              enableSuggestions: !obscureText,
              autofocus: autofocus,
              validator: validator,
              textInputAction: textInputAction,
              autofillHints: autofillHints,
              onFieldSubmitted:
                  onSubmitted == null ? null : (_) => onSubmitted!(),
              style: AppTextStyles.inputText,
              decoration: InputDecoration(
                hintText: placeholder,
                helperText: helper,
                helperMaxLines: 3,
                errorMaxLines: 3,
                suffixIcon: suffix,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Password field with its own show/hide toggle.
class AuthPasswordField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final String? helper;
  final String? Function(String?)? validator;
  final TextInputAction textInputAction;
  final Iterable<String> autofillHints;
  final VoidCallback? onSubmitted;

  const AuthPasswordField({
    super.key,
    required this.label,
    required this.controller,
    this.helper,
    this.validator,
    this.textInputAction = TextInputAction.done,
    this.autofillHints = const [AutofillHints.password],
    this.onSubmitted,
  });

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return AuthTextField(
      label: widget.label,
      controller: widget.controller,
      helper: widget.helper,
      validator: widget.validator,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onSubmitted: widget.onSubmitted,
      obscureText: _hidden,
      suffix: IconButton(
        tooltip: _hidden ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
        color: AppColors.textSecondary,
        icon: Icon(
          _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    );
  }
}

// ── Google button ────────────────────────────────────────────────────────────

/// Full-width "Tiếp tục với Google" button (ADR 0006: the one social door).
class GoogleSignInButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool loading;

  const GoogleSignInButton({
    super.key,
    required this.onPressed,
    this.loading = false,
  });

  // Google's "G" in its required brand colors.
  static const String _logo = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
<path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
<path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
<path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
<path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
</svg>''';

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return OutlinedButton(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.surfaceLight,
        disabledBackgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        disabledForegroundColor: AppColors.textSecondary,
        side: const BorderSide(color: AppColors.borderColor),
        shape: const StadiumBorder(),
        minimumSize: const Size.fromHeight(AppSpacing.minTouchTarget),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        textStyle: AppTextStyles.buttonTextMedium,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox.square(
            dimension: 20,
            child: loading
                ? const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.cyanLight,
                  )
                : ExcludeSemantics(child: SvgPicture.string(_logo)),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Flexible(
            child: Text('Tiếp tục với Google', textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

// ── Misc ─────────────────────────────────────────────────────────────────────

/// Inline failure message, announced by screen readers when it appears.
class AuthErrorBanner extends StatelessWidget {
  final String? message;

  const AuthErrorBanner({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    if (message == null || message!.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        liveRegion: true,
        child: AppSurface(
          backgroundColor: AppColors.errorSurface,
          borderColor: AppColors.error,
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 20,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  message!,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Row(
        children: [
          Expanded(child: Divider(color: AppColors.dividerColor)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Text('hoặc', style: AppTextStyles.bodyMedium),
          ),
          Expanded(child: Divider(color: AppColors.dividerColor)),
        ],
      ),
    );
  }
}

/// "Question? Action" line that wraps at large text sizes.
class AuthSwitchLink extends StatelessWidget {
  final String question;
  final String action;
  final VoidCallback? onPressed;

  const AuthSwitchLink({
    super.key,
    required this.question,
    required this.action,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(question, style: AppTextStyles.bodyMedium),
          AppButton.text(label: action, onPressed: onPressed),
        ],
      ),
    );
  }
}
