import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/logger.dart';
import '../../shared/widgets/ui/ui.dart';
import 'auth.dart';
import 'domain/auth_input.dart';
import 'widgets/auth_widgets.dart';

/// Password Reset (ADR 0006): email, then 6-digit code and new password.
///
/// The same flow re-arms a password disabled by Account Linking and lets a
/// Google-first account add a password.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();

  bool _codeStep = false;
  bool _isSending = false;
  bool _isResetting = false;
  String? _error;

  bool get _busy => _isSending || _isResetting;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_busy) return;
    // On the code step this is "send again": the email is already valid.
    if (!_codeStep && !_formKey.currentState!.validate()) return;
    final resend = _codeStep;

    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      await ref
          .read(authServiceProvider)
          .forgotPassword(email: _email.text.trim());
      if (!mounted) return;
      setState(() => _codeStep = true);
      if (resend) {
        AppSnackBar.showInfo(
          context,
          'Đã yêu cầu mã mới. Hãy dùng mã trong email gần nhất.',
        );
      }
    } catch (e) {
      AppLogger.error('ForgotPassword', 'Request failed', e);
      if (mounted) setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isResetting = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).resetPassword(
            email: _email.text.trim(),
            code: _code.text.trim(),
            newPassword: _password.text,
          );
      if (!mounted) return;
      TextInput.finishAutofillContext();
      AppSnackBar.showSuccess(
        context,
        'Đã đổi mật khẩu. Hãy đăng nhập bằng mật khẩu mới.',
      );
      _backToLogin();
    } catch (e) {
      AppLogger.error('ForgotPassword', 'Reset failed', e);
      if (mounted) setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isResetting = false);
    }
  }

  void _changeEmail() => setState(() {
        _codeStep = false;
        _error = null;
        _code.clear();
      });

  void _backToLogin() =>
      context.canPop() ? context.pop() : context.go('/login');

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_codeStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _changeEmail();
      },
      child: AuthScaffold(
        hero: AuthHero(
          title: _codeStep ? 'Nhập mã 6 số' : 'Đặt lại mật khẩu',
          subtitle: _codeStep
              ? 'Nếu ${_email.text.trim()} đã có tài khoản, mã sẽ tới hộp thư '
                  'và dùng được trong 10 phút.'
              : 'Nhập email của tài khoản để nhận mã 6 số.',
          onBack: _codeStep ? _changeEmail : _backToLogin,
        ),
        children: [
          AuthErrorBanner(message: _error),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _codeStep ? _codeFields() : _emailFields(),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _emailFields() => [
        AuthTextField(
          key: const ValueKey('email'),
          label: 'Email',
          controller: _email,
          placeholder: 'ten@gmail.com',
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          onSubmitted: _requestCode,
          validator: validateEmail,
        ),
        AppButton.primary(
          label: 'Gửi mã',
          expand: true,
          isLoading: _isSending,
          onPressed: _busy ? null : _requestCode,
        ),
      ];

  List<Widget> _codeFields() => [
        AuthTextField(
          key: const ValueKey('code'),
          label: 'Mã 6 số',
          controller: _code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          validator: (value) =>
              (value ?? '').length == 6 ? null : 'Mã gồm đúng 6 chữ số',
        ),
        AuthPasswordField(
          label: 'Mật khẩu mới',
          controller: _password,
          helper: 'Ít nhất 8 ký tự.',
          autofillHints: const [AutofillHints.newPassword],
          onSubmitted: _resetPassword,
          validator: validateNewPassword,
        ),
        AppButton.primary(
          label: 'Đổi mật khẩu',
          expand: true,
          isLoading: _isResetting,
          onPressed: _busy ? null : _resetPassword,
        ),
        const SizedBox(height: AppSpacing.xl),
        // Names a fallback on purpose. Transactional email needs a sending
        // domain the project does not own yet, so the code may never arrive;
        // "check your spam folder" alone would leave people stuck.
        AppSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Không thấy mã?', style: AppTextStyles.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Xem cả mục thư rác. Nếu bạn từng đăng nhập bằng Google, hãy '
                'quay lại và chọn "Tiếp tục với Google", không cần mật khẩu.',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              const Text(
                'Vẫn chưa được thì nhắn tới email hỗ trợ trên trang Wafubi ở '
                'Google Play để được cấp mã.',
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                children: [
                  AppButton.text(
                    label: 'Gửi lại mã',
                    isLoading: _isSending,
                    onPressed: _busy ? null : _requestCode,
                  ),
                  AppButton.text(
                    label: 'Đổi email',
                    onPressed: _busy ? null : _changeEmail,
                  ),
                ],
              ),
            ],
          ),
        ),
      ];
}
