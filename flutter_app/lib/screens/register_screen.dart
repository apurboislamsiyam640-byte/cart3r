import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../widgets/common_widgets.dart';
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
  void dispose() {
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
        showMessage(context,
            'অ্যাকাউন্ট তৈরি হয়েছে! ${formatWelcome()} ওয়েলকাম বোনাস ওয়ালেটে যোগ হয়েছে।');
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on ApiException catch (e) {
      // e.g. duplicate Gmail / WhatsApp number — message comes from server.
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String formatWelcome() => '৳${AppConfig.welcomeBonus.toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('অ্যাকাউন্ট খুলুন')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: Cart3rLogo(size: 64, showWordmark: false)),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'পুরো নাম',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().length < 3) ? 'সঠিক নাম লিখুন' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _whatsapp,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp মোবাইল নম্বর',
                    prefixIcon: Icon(Icons.chat_outlined),
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (value.length < 11) return 'সঠিক মোবাইল নম্বর লিখুন';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Gmail ঠিকানা',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (!value.contains('@') || !value.contains('.')) {
                      return 'সঠিক Gmail ঠিকানা লিখুন';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'পাসওয়ার্ড',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _obscure ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) =>
                      (v == null || v.length < 6)
                          ? 'কমপক্ষে ৬ অক্ষরের পাসওয়ার্ড দিন'
                          : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _referral,
                  decoration: const InputDecoration(
                    labelText: 'রেফারেল কোড (থাকলে)',
                    prefixIcon: Icon(Icons.card_giftcard_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'কোনো OTP লাগবে না। অ্যাকাউন্ট খুললেই ওয়ালেটে ৳৫০ ওয়েলকাম বোনাস যোগ হবে।',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 18),
                GradientButton(
                  label: 'অ্যাকাউন্ট তৈরি করুন',
                  loading: _loading,
                  onPressed: _loading ? null : _submit,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  child: const Text('আগে থেকেই অ্যাকাউন্ট আছে? লগইন করুন'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
