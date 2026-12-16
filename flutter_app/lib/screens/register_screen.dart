import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../services/welcome_voice.dart';
import '../widgets/common_widgets.dart';
import '../widgets/helicopter_entrance.dart';
import 'login_screen.dart';

/// Registration WITHOUT any OTP verification:
/// full name, WhatsApp number, Gmail, password, optional referral code.
/// On success the server creates the user id, referral code and wallet and
/// credits the ৳50 welcome bonus exactly once (all server-side).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    // Wake the (possibly cold) server while the user fills the form, so
    // the registration request itself answers fast. Fire-and-forget.
    context.read<ApiService>().warmUp();
    // Bengali welcome voice with the entrance animation (best-effort,
    // tap animation or leave screen to stop; never blocks the form).
    WelcomeVoice.instance.speakWelcome();
  }

  @override
  void dispose() {
    WelcomeVoice.instance.stop();
    for (final c in [_name, _whatsapp, _email, _password, _referral]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context.read<AuthProvider>().register(
            name: _name.text.trim(),
            whatsapp: _whatsapp.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            referralCode: _referral.text.trim(),
          );
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t(
                'অ্যাকাউন্ট সফলভাবে তৈরি হয়েছে। ${formatWelcome()} ওয়েলকাম বোনাস আপনার ওয়ালেটে যোগ হয়েছে।',
                'Your account has been created successfully. A ${formatWelcome()} welcome bonus has been added to your wallet.'));
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on ApiException catch (e) {
      // e.g. duplicate Gmail / WhatsApp number — message comes from server.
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

  String formatWelcome() => '৳${AppConfig.welcomeBonus.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('অ্যাকাউন্ট খুলুন', 'Create Account'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const HelicopterEntrance(height: 340),
                const Center(child: Cart3rLogo(size: 64, showWordmark: false)),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: lang.t('পুরো নাম', 'Full Name'),
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                  validator: (v) => (v == null || v.trim().length < 3)
                      ? lang.t('আপনার সঠিক পুরো নাম লিখুন',
                          'Please enter your full name')
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _whatsapp,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText:
                        lang.t('WhatsApp মোবাইল নম্বর', 'WhatsApp Mobile Number'),
                    prefixIcon: const Icon(Icons.chat_outlined),
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (value.length < 11) {
                      return lang.t('সঠিক মোবাইল নম্বর লিখুন',
                          'Please enter a valid mobile number');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: lang.t('Gmail ঠিকানা', 'Gmail Address'),
                    prefixIcon: const Icon(Icons.mail_outline),
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (!value.contains('@') || !value.contains('.')) {
                      return lang.t('সঠিক Gmail ঠিকানা লিখুন',
                          'Please enter a valid Gmail address');
                    }
                    return null;
                  },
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
                  validator: (v) => (v == null || v.length < 6)
                      ? lang.t('কমপক্ষে ৬ অক্ষরের পাসওয়ার্ড দিন',
                          'Please use a password of at least 6 characters')
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _referral,
                  decoration: InputDecoration(
                    labelText:
                        lang.t('রেফারেল কোড (যদি থাকে)', 'Referral Code (if any)'),
                    prefixIcon: const Icon(Icons.card_giftcard_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  lang.t(
                      'কোনো OTP-এর প্রয়োজন নেই। অ্যাকাউন্ট তৈরি হলেই ${formatWelcome()} ওয়েলকাম বোনাস আপনার ওয়ালেটে যোগ হবে।',
                      'No OTP is required. As soon as your account is created, a ${formatWelcome()} welcome bonus will be added to your wallet.'),
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 18),
                GradientButton(
                  label: lang.t('অ্যাকাউন্ট তৈরি করুন', 'Create Account'),
                  loading: _loading,
                  onPressed: _loading ? null : _submit,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  child: Text(lang.t('ইতিমধ্যে অ্যাকাউন্ট আছে? লগইন করুন',
                      'Already have an account? Log in')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
