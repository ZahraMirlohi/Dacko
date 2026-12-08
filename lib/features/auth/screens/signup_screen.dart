// lib/features/auth/screens/signup_screen.dart

import '/core/logging/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/features/profile/screens/terms_and_conditions_screen.dart';
import '/l10n/app_strings.dart';
import '/providers/auth_provider.dart';
import '/providers/theme_provider.dart';
import '/services/sound_service.dart';
import '../widgets/auth_widgets.dart';
import 'phone_code_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  bool _agree = false;
  bool _loading = false;
  bool _googleLoading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _signup() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agree) {
      setState(() => _error = context.tr('auth.err_terms'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    try {
      await auth.sendPhoneCode(_phone.text, createUser: true);
      if (!mounted) return;
      navigator.push(
        MaterialPageRoute(
          builder: (_) => PhoneCodeScreen(
            phone: _phone.text.trim(),
            signup: true,
            name: _name.text.trim(),
          ),
        ),
      );
    } catch (e, stk) {
      Log.e('signup', '_signup failed', error: e, stack: stk);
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
      Log.e('signup', '_google failed', error: e, stack: stk);
      if (mounted) setState(() => _error = context.tr('auth.err_google'));
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    return AuthShell(
      title: context.tr('auth.signup_title'),
      subtitle: context.tr('auth.signup_sub'),
      showBack: true,
      children: [
        if (_error != null) AuthMessage(text: _error!),
        Form(
          key: _formKey,
          child: Column(
            children: [
              AuthField(
                controller: _name,
                label: context.tr('auth.name'),
                icon: Icons.person_rounded,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? context.tr('auth.err_name_required')
                    : null,
              ),
              const SizedBox(height: 14),
              AuthField(
                controller: _phone,
                label: context.tr('auth.phone'),
                icon: Icons.phone_android_rounded,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.telephoneNumber],
                onSubmitted: (_) => _signup(),
                validator: (v) => AuthValidators.phone(context, v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            context.tr('auth.agree_terms'),
            style: TextStyle(color: theme.textColor, fontSize: 13),
          ),
          subtitle: GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const TermsAndConditionsScreen(),
              ),
            ),
            child: Text(
              context.tr('auth.terms_link'),
              style: TextStyle(
                color: theme.primaryColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        AuthButton(
          label: context.tr('auth.signup_btn'),
          onPressed: _signup,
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
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              context.tr('auth.have_account'),
              style: TextStyle(color: theme.textSecondaryColor),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('auth.go_login')),
            ),
          ],
        ),
      ],
    );
  }
}
