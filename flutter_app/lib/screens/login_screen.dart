import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../services/welcome_voice.dart';
import '../widgets/common_widgets.dart';
import '../widgets/helicopter_entrance.dart';
import 'register_screen.dart';

/// Login with Gmail OR WhatsApp number + password. No OTP.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    // Wake the (possibly cold) server while the user types, so the login
    // request itself answers fast. Fire-and-forget.
    context.read<ApiService>().warmUp();
    WelcomeVoice.instance.speakLogin();
  }

  @override
  void dispose() {
    WelcomeVoice.instance.stop();
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context
          .read<AuthProvider>()
          .login(_identifier.text.trim(), _password.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      // The server may temporarily lock the account after repeated wrong
      // passwords and flags it for admin review — its message is shown as-is.
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      // Non-server failure (e.g. a device-side platform/storage error):
      // never leave the user staring at a silent spinner.
      if (mounted) {
        showMessage(
          context,
          context.read<LanguageController>().t(
              'কিছু একটা সমস্যা হয়েছে। অ্যাপের ডাটা ক্লিয়ার করে আবার চেষ্টা করুন।',
              'Something went wrong. Please clear the app data and try again.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('লগইন', 'Log In'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                const HelicopterEntrance(height: 340),
                const Center(child: Cart3rLogo(size: 72, showWordmark: false)),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _identifier,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText:
                        lang.t('Gmail অথবা WhatsApp নম্বর', 'Gmail or WhatsApp Number'),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? lang.t('আপনার Gmail বা WhatsApp নম্বর লিখুন',
                          'Please enter your Gmail or WhatsApp number')
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: lang.t('পাসওয়ার্ড', 'Password'),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _obscure ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v == null || v.isEmpty)
                      ? lang.t('পাসওয়ার্ড লিখুন', 'Please enter your password')
                      : null,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 8),
                // Forgot-password entry hidden for now (user request, 2026-12-10):
                // email-code reset cannot deliver codes until SMTP is configured
                // on the server. The ResetPasswordScreen stays in the project and
                // this link returns once email sending works.
                const SizedBox(height: 10),
                GradientButton(
                  label: lang.t('লগইন করুন', 'Log In'),
                  loading: _loading,
                  onPressed: _loading ? null : _submit,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const RegisterScreen()),
                  ),
                  child: Text(lang.t('নতুন অ্যাকাউন্ট খুলুন', 'Create a New Account')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
