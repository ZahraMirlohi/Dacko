// lib/features/auth/screens/login_screen.dart

import '/core/logging/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/l10n/app_strings.dart';
import '/providers/auth_provider.dart';
import '/providers/theme_provider.dart';
import '/services/sound_service.dart';
import '../widgets/auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();

  bool _loading = false;
  bool _googleLoading = false;
  bool _emailMode = false; // حساب‌های قدیمیِ با ایمیل
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    try {
      if (_emailMode) {
        await auth.signInWithEmail(_phone.text, _password.text);
      } else {
        await auth.signInWithPhone(_phone.text, _password.text);
      }
      // صفحهٔ اصلی خودکار باز می‌شود (HeroApp به وضعیت ورود گوش می‌دهد)
    } catch (e, stk) {
      Log.e('login', '_login failed', error: e, stack: stk);
      SoundService.instance.play(Sfx.error);
      if (mounted) setState(() => _error = authErrorText(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _googleLoading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    try {
      await auth.signInWithGoogle();
    } catch (e, stk) {
      Log.e('login', '_google failed', error: e, stack: stk);
      if (mounted) setState(() => _error = context.tr('auth.err_google'));
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return AuthShell(
      title: context.tr('auth.login_title'),
      subtitle: context.tr('auth.login_sub'),
      children: [
        if (_error != null) AuthMessage(text: _error!),
        Form(
          key: _formKey,
          child: Column(
            children: [
              AuthField(
                controller: _phone,
                label: context.tr(_emailMode ? 'auth.email' : 'auth.phone'),
                icon: _emailMode
                    ? Icons.email_rounded
                    : Icons.phone_android_rounded,
                keyboardType: _emailMode
                    ? TextInputType.emailAddress
                    : TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: [
                  _emailMode ? AutofillHints.email : AutofillHints.telephoneNumber
                ],
                validator: (v) => _emailMode
                    ? AuthValidators.email(context, v)
                    : AuthValidators.phone(context, v),
              ),
              const SizedBox(height: 14),
              AuthField(
                controller: _password,
                label: context.tr('auth.password'),
                icon: Icons.lock_rounded,
                isPassword: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _login(),
                validator: (v) => (v == null || v.isEmpty)
                    ? context.tr('auth.err_password_required')
                    : null,
              ),
            ],
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ForgotPasswordScreen(initialPhone: _phone.text.trim()),
              ),
            ),
            child: Text(context.tr('auth.forgot')),
          ),
        ),
        const SizedBox(height: 4),
        AuthButton(
          label: context.tr('auth.login_btn'),
          onPressed: _login,
          isLoading: _loading,
        ),
        const SizedBox(height: 18),
        if (AuthProvider.googleEnabled) ...[
        Row(
          children: [
            Expanded(child: Divider(color: theme.borderColor)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                context.tr('auth.or'),
                style: TextStyle(color: theme.textSecondaryColor),
              ),
            ),
            Expanded(child: Divider(color: theme.borderColor)),
          ],
        ),
        const SizedBox(height: 18),
        AuthButton(
          label: context.tr('auth.google'),
          icon: Icons.g_mobiledata_rounded,
          filled: false,
          onPressed: _google,
          isLoading: _googleLoading,
        ),
        ],
        TextButton(
          onPressed: () => setState(() {
            _emailMode = !_emailMode;
            _phone.clear();
            _error = null;
          }),
          child: Text(context.tr(_emailMode ? 'auth.use_phone' : 'auth.use_email')),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              context.tr('auth.no_account'),
              style: TextStyle(color: theme.textSecondaryColor),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SignupScreen()),
              ),
              child: Text(context.tr('auth.go_signup')),
            ),
          ],
        ),
      ],
    );
  }
}
