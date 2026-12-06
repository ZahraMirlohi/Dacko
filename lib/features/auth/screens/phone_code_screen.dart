// lib/features/auth/screens/phone_code_screen.dart
//
// ثبت‌نام و بازیابی رمز با پیامک: اول کد ۶ رقمی، بعد انتخاب رمز.

import '/core/logging/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/l10n/app_strings.dart';
import '/providers/auth_provider.dart';
import '/services/sound_service.dart';
import '../widgets/auth_widgets.dart';

class PhoneCodeScreen extends StatefulWidget {
  final String phone;
  final bool signup; // false = بازیابی رمز
  final String? name;
  const PhoneCodeScreen({
    super.key,
    required this.phone,
    required this.signup,
    this.name,
  });

  @override
  State<PhoneCodeScreen> createState() => _PhoneCodeScreenState();
}

class _PhoneCodeScreenState extends State<PhoneCodeScreen> {
  final _codeKey = GlobalKey<FormState>();
  final _pwKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late final AuthProvider _auth;
  bool _verified = false; // مرحلهٔ دوم: انتخاب رمز
  bool _done = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
  }

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    // وسط راه رها شد: نشست موقت بسته شود
    if (_verified && !_done) _auth.cancelRecovery();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_codeKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _auth.verifyPhoneCode(widget.phone, normalizeCode(_code.text),
          signup: widget.signup);
      if (mounted) setState(() => _verified = true);
    } catch (e, stk) {
      Log.e('phone_code', '_verify failed', error: e, stack: stk);
      SoundService.instance.play(Sfx.error);
      if (mounted) setState(() => _error = authErrorText(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _savePassword() async {
    if (!_pwKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await _auth.completePhoneSetup(_password.text,
          name: widget.signup ? widget.name : null);
      _done = true;
      if (mounted) navigator.popUntil((r) => r.isFirst);
    } catch (e, stk) {
      Log.e('phone_code', '_savePassword failed', error: e, stack: stk);
      if (mounted) setState(() => _error = authErrorText(context, e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      await _auth.sendPhoneCode(widget.phone, createUser: widget.signup);
    } catch (e, stk) {
      Log.e('phone_code', '_resend failed', error: e, stack: stk);
      if (mounted) setState(() => _error = authErrorText(context, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_verified) {
      return AuthShell(
        title: context.tr('auth.setpw_title'),
        subtitle: context.tr('auth.setpw_body'),
        children: [
          if (_error != null) AuthMessage(text: _error!),
          Form(
            key: _pwKey,
            child: Column(
              children: [
                AuthField(
                  controller: _password,
                  label: context.tr('auth.password'),
                  icon: Icons.lock_rounded,
                  isPassword: true,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: (v) => AuthValidators.password(context, v),
                ),
                const SizedBox(height: 14),
                AuthField(
                  controller: _confirm,
                  label: context.tr('auth.confirm_password'),
                  icon: Icons.lock_outline_rounded,
                  isPassword: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _savePassword(),
                  validator: (v) => v != _password.text
                      ? context.tr('auth.err_password_mismatch')
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AuthButton(
            label: context.tr('auth.setpw_btn'),
            onPressed: _savePassword,
            isLoading: _loading,
          ),
        ],
      );
    }
    return AuthShell(
      title: context.tr('auth.code_title'),
      subtitle: context.tr('auth.code_body', {'phone': widget.phone}),
      showBack: true,
      children: [
        if (_error != null) AuthMessage(text: _error!),
        Form(
          key: _codeKey,
          child: AuthField(
            controller: _code,
            label: context.tr('auth.code_label'),
            icon: Icons.sms_rounded,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            onSubmitted: (_) => _verify(),
            validator: (v) => normalizeCode(v ?? '').trim().length == 6
                ? null
                : context.tr('auth.err_code_invalid'),
          ),
        ),
        const SizedBox(height: 20),
        AuthButton(
          label: context.tr('auth.code_btn'),
          onPressed: _verify,
          isLoading: _loading,
        ),
        const SizedBox(height: 12),
        ResendButton(onResend: _resend),
      ],
    );
  }
}
