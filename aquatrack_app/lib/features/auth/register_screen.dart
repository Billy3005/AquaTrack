import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/session.dart';
import '../../core/theme/app_spacing.dart';
import '../../shared/widgets/ui/ui.dart';
import 'auth.dart';
import 'domain/auth_input.dart';
import 'widgets/auth_widgets.dart';

/// Register screen: email/password + Google Sign-In (ADR 0006: with Google,
/// sign-up and sign-in are the same find-or-create door).
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();

  bool _submitted = false;
  bool _showReferral = false;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _error;

  bool get _busy => _isLoading || _isGoogleLoading;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _error = null;
    });
    final email = _email.text.trim();
    final referral = _referral.text.trim().toUpperCase();
    await ref.read(authStateProvider.notifier).register(
          email: email,
          password: _password.text,
          // The display name lives in fullName.
          username: usernameFromEmail(email),
          fullName: _name.text.trim(),
          referralCode: referral.isEmpty ? null : referral,
        );
    if (!mounted) return;
    setState(() => _isLoading = false);
    _finish();
  }

  Future<void> _signUpWithGoogle() async {
    setState(() {
      _isGoogleLoading = true;
      _error = null;
    });
    await ref.read(authStateProvider.notifier).loginWithGoogle();
    if (!mounted) return;
    setState(() => _isGoogleLoading = false);
    _finish();
  }

  /// Not signed in and no error means the Google picker was closed: stay quiet.
  void _finish() {
    final auth = ref.read(authStateProvider);
    if (!auth.isAuthenticated || auth.currentUser == null) {
      setState(() => _error = auth.error);
      return;
    }
    TextInput.finishAutofillContext();
    resetUserSession(ref);
    context.go(auth.needsOnboarding ? '/onboarding' : '/');
  }

  void _backToLogin() =>
      context.canPop() ? context.pop() : context.go('/login');

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      hero: AuthHero(
        title: 'Tạo tài khoản',
        subtitle: 'Để lưu lượng nước bạn uống và không mất khi đổi máy.',
        onBack: _backToLogin,
      ),
      children: [
        AuthErrorBanner(message: _error),
        Form(
          key: _formKey,
          autovalidateMode: _submitted
              ? AutovalidateMode.onUserInteraction
              : AutovalidateMode.disabled,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  label: 'Tên của bạn',
                  controller: _name,
                  placeholder: 'Minh',
                  helper: 'Bạn bè sẽ thấy tên này.',
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  validator: (value) => (value?.trim() ?? '').length < 2
                      ? 'Nhập tên có ít nhất 2 ký tự'
                      : null,
                ),
                AuthTextField(
                  label: 'Email',
                  controller: _email,
                  placeholder: 'ten@gmail.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.newUsername,
                    AutofillHints.email,
                  ],
                  validator: validateEmail,
                ),
                AuthPasswordField(
                  label: 'Mật khẩu',
                  controller: _password,
                  helper: 'Ít nhất 8 ký tự. Chạm hình con mắt để xem lại.',
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: _showReferral
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: _showReferral ? null : _register,
                  validator: validateNewPassword,
                ),
                if (_showReferral)
                  AuthTextField(
                    label: 'Mã giới thiệu',
                    controller: _referral,
                    placeholder: 'AQUA-X7K2P9',
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onSubmitted: _register,
                  )
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton.text(
                      label: 'Tôi có mã giới thiệu',
                      onPressed: () => setState(() => _showReferral = true),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        AppButton.primary(
          label: 'Tạo tài khoản',
          expand: true,
          isLoading: _isLoading,
          onPressed: _busy ? null : _register,
        ),
        const AuthOrDivider(),
        GoogleSignInButton(
          loading: _isGoogleLoading,
          onPressed: _busy ? null : _signUpWithGoogle,
        ),
        AuthSwitchLink(
          question: 'Đã có tài khoản?',
          action: 'Đăng nhập',
          onPressed: _busy ? null : _backToLogin,
        ),
      ],
    );
  }
}
