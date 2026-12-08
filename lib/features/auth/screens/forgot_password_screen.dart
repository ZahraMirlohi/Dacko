// lib/features/auth/screens/forgot_password_screen.dart
//
// بازیابی رمز با پیامک: شماره را می‌گیرد، کد می‌فرستد و صفحهٔ کد/رمز جدید باز می‌شود.

import '/core/logging/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '/l10n/app_strings.dart';
import '/providers/auth_provider.dart';
import '../widgets/auth_widgets.dart';
import 'phone_code_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  final String initialPhone;
  const ForgotPasswordScreen({super.key, this.initialPhone = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailKey = GlobalKey<FormState>();
  late final TextEditingController _phone =
      TextEditingController(text: widget.initialPhone);
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_emailKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context
          .read<AuthProvider>()
          .sendPhoneCode(_phone.text, createUser: false);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PhoneCodeScreen(phone: _phone.text.trim(), signup: false),
        ),
      );
    } catch (e, stk) {
      Log.e('forgot_password', '_send failed', error: e, stack: stk);
      if (mounted) {
        final notFound = e is AuthException &&
            e.message.toLowerCase().contains('signups not allowed');
        setState(() => _error = notFound
            ? context.tr('auth.err_phone_not_found')
            : authErrorText(context, e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // اگر لینک باز شد و صفحهٔ رمز جدید جای صفحهٔ اصلی نشست، این صفحه باید کنار برود
    final needsReset = context.select<AuthProvider, bool>((a) => a.needsPasswordReset);
    if (needsReset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });
    }
    return AuthShell(
      title: context.tr('auth.forgot_title'),
      subtitle: context.tr('auth.forgot_body'),
      showBack: true,
      children: [
        if (_error != null) AuthMessage(text: _error!),
        Form(
          key: _emailKey,
          child: AuthField(
            controller: _phone,
            label: context.tr('auth.phone'),
            icon: Icons.phone_android_rounded,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _send(),
            validator: (v) => AuthValidators.phone(context, v),
          ),
        ),
        const SizedBox(height: 20),
        AuthButton(
          label: context.tr('auth.forgot_send'),
          onPressed: _send,
          isLoading: _loading,
        ),
      ],
    );
  }
}
