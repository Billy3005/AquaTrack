import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/session.dart';
import '../../shared/widgets/ui/ui.dart';
import 'auth.dart';
import 'domain/auth_input.dart';
import 'widgets/auth_widgets.dart';

/// Login screen: email/password + Google Sign-In (ADR 0006).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _submitted = false;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _error;

  bool get _busy => _isLoading || _isGoogleLoading;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy) return;
    setState(() => _submitted = true);
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _isLoading = true;
      _error = null;
    });
    await ref.read(authStateProvider.notifier).login(
          email: _email.text.trim(),
          password: _password.text,
        );
    if (!mounted) return;
    setState(() => _isLoading = false);
    _finish();
  }

  Future<void> _loginWithGoogle() async {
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
    // Clear any cached data from a previous account.
    resetUserSession(ref);
    context.go(auth.needsOnboarding ? '/onboarding' : '/');
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      hero: const AuthHero(
        title: 'Chào mừng trở lại',
        subtitle: 'Đăng nhập để ghi tiếp lượng nước hôm nay.',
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
                  label: 'Email',
                  controller: _email,
                  placeholder: 'ten@gmail.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                  ],
                  validator: validateEmail,
                ),
                AuthPasswordField(
                  label: 'Mật khẩu',
                  controller: _password,
                  onSubmitted: _login,
                  validator: (value) =>
                      (value ?? '').isEmpty ? 'Nhập mật khẩu của bạn' : null,
                ),
              ],
            ),
          ),
        ),
        AppButton.primary(
          label: 'Đăng nhập',
          expand: true,
          isLoading: _isLoading,
          onPressed: _busy ? null : _login,
        ),
        Center(
          child: AppButton.text(
            label: 'Quên mật khẩu?',
            onPressed: _busy ? null : () => context.push('/forgot-password'),
          ),
        ),
        const AuthOrDivider(),
        GoogleSignInButton(
          loading: _isGoogleLoading,
          onPressed: _busy ? null : _loginWithGoogle,
        ),
        AuthSwitchLink(
          question: 'Chưa có tài khoản?',
          action: 'Tạo tài khoản',
          onPressed: _busy ? null : () => context.push('/register'),
        ),
      ],
    );
  }
}
