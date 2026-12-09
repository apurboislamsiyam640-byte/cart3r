import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../widgets/common_widgets.dart';

/// Forgot-password flow (no login required):
///   1. Enter the account Gmail -> server e-mails a 6-digit reset code.
///   2. Enter the code + a new password -> password is reset, back to login.
///
/// The server never reveals whether a Gmail is registered, so step 1 always
/// moves on; if no account exists, no code simply ever arrives.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _gmailKey = GlobalKey<FormState>();
  final _resetKey = GlobalKey<FormState>();
  final _gmail = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _codeSent = false;
  bool _loading = false;
  bool _obscure = true;

  @override
  void dispose() {
    _gmail.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_gmailKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context
          .read<ApiService>()
          .forgotPassword(_gmail.text.trim().toLowerCase());
      if (mounted) setState(() => _codeSent = true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (!_resetKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context.read<ApiService>().resetPassword(
            gmail: _gmail.text.trim().toLowerCase(),
            code: _code.text.trim(),
            newPassword: _password.text,
          );
      if (!mounted) return;
      final lang = context.read<LanguageController>();
      showMessage(
          context,
          lang.t('পাসওয়ার্ড বদলানো হয়েছে! নতুন পাসওয়ার্ড দিয়ে লগইন করুন।',
              'Password changed! Log in with your new password.'));
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('পাসওয়ার্ড রিসেট', 'Reset Password'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 12),
              const Center(child: Cart3rLogo(size: 72, showWordmark: false)),
              const SizedBox(height: 24),
              if (!_codeSent) ...[
                Text(
                  lang.t(
                      'আপনার অ্যাকাউন্টের Gmail ঠিকানা লিখুন। ওই Gmail-এ একটি ৬ সংখ্যার রিসেট কোড পাঠানো হবে।',
                      'Enter your account Gmail address. A 6-digit reset code will be sent to that Gmail.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Form(
                  key: _gmailKey,
                  child: TextFormField(
                    controller: _gmail,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: lang.t('Gmail ঠিকানা', 'Gmail Address'),
                      prefixIcon: const Icon(Icons.mail_outline),
                    ),
                    validator: (v) {
                      final s = (v ?? '').trim();
                      if (s.isEmpty || !s.contains('@') || !s.contains('.')) {
                        return lang.t('সঠিক Gmail ঠিকানা লিখুন',
                            'Please enter a valid Gmail address');
                      }
                      return null;
                    },
                    onFieldSubmitted: (_) => _sendCode(),
                  ),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  label: lang.t('কোড পাঠান', 'Send Code'),
                  loading: _loading,
                  onPressed: _loading ? null : _sendCode,
                ),
              ] else ...[
                Text(
                  lang.t(
                      'যদি এই Gmail দিয়ে অ্যাকাউন্ট থাকে, তাহলে একটি ৬ সংখ্যার কোড পাঠানো হয়েছে। কোডটি ১০ মিনিটের মধ্যে ব্যবহার করুন। Gmail-এর Inbox (প্রয়োজনে Spam ফোল্ডার) চেক করুন।',
                      'If an account exists for this Gmail, a 6-digit code has been sent. Use it within 10 minutes. Check your Gmail inbox (and the Spam folder if needed).'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Form(
                  key: _resetKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _code,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: lang.t('৬ সংখ্যার কোড', '6-Digit Code'),
                          prefixIcon: const Icon(Icons.pin_outlined),
                          counterText: '',
                        ),
                        validator: (v) {
                          final s = (v ?? '').trim();
                          if (s.length != 6 ||
                              int.tryParse(s) == null) {
                            return lang.t('ইমেইলে পাওয়া ৬ সংখ্যার কোডটি লিখুন',
                                'Enter the 6-digit code from the e-mail');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: lang.t('নতুন পাসওয়ার্ড', 'New Password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure
                                ? Icons.visibility_off
                                : Icons.visibility),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 6)
                            ? lang.t('পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে',
                                'Password must be at least 6 characters')
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _confirm,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: lang.t(
                              'নতুন পাসওয়ার্ড আবার লিখুন', 'Confirm New Password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                        ),
                        validator: (v) => v != _password.text
                            ? lang.t('দুটি পাসওয়ার্ড মিলছে না',
                                'The two passwords do not match')
                            : null,
                        onFieldSubmitted: (_) => _reset(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  label: lang.t('পাসওয়ার্ড রিসেট করুন', 'Reset Password'),
                  loading: _loading,
                  onPressed: _loading ? null : _reset,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _loading ? null : _sendCode,
                  child: Text(lang.t('কোড পাইনি — আবার পাঠান',
                      "Didn't get a code — send again")),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
