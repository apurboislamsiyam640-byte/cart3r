import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/app_notification.dart';
import '../models/wallet_model.dart';
import '../models/withdrawal_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Withdraw request: bKash / Nagad / Rocket + account number + amount.
/// Minimum is the server setting (default ৳200). New requests start as
/// Pending; the admin approves (Paid) or rejects them from the Admin Panel.
class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  final _formKey = GlobalKey<FormState>();
  final _account = TextEditingController();
  final _amount = TextEditingController();
  WithdrawMethod _method = WithdrawMethod.bkash;
  Wallet? _wallet;
  AppSettings _settings = const AppSettings();
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _account.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<ApiService>();
      final wallet = await api.wallet();
      var settings = const AppSettings();
      try {
        settings = await api.settings();
      } catch (_) {
        settings = AppSettings(minWithdraw: AppConfig.defaultMinWithdraw);
      }
      if (mounted) {
        setState(() {
          _wallet = wallet;
          _settings = settings;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await context.read<ApiService>().createWithdrawal(
            method: _method,
            accountNumber: _account.text.trim(),
            amount: double.parse(_amount.text.trim()),
          );
      if (mounted) {
        showMessage(context,
            'উইথড্র রিকোয়েস্ট পাঠানো হয়েছে! অবস্থা: Pending — Admin অনুমোদন করলে Paid হবে।');
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = _wallet?.availableBalance ?? 0;
    return GradientScaffold(
      appBar: AppBar(title: const Text('উইথড্র রিকোয়েস্ট')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassCard(
                        gradient: AppColors.balanceGradient,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('তোলার যোগ্য ব্যালেন্স',
                                style: TextStyle(color: Colors.white70)),
                            const SizedBox(height: 6),
                            Text(formatTaka(available),
                                style: const TextStyle(
                                    fontSize: 26, fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text('পেমেন্ট মাধ্যম বেছে নিন',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      for (final method in WithdrawMethod.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GlassCard(
                            onTap: () => setState(() => _method = method),
                            child: Row(
                              children: [
                                Icon(
                                  method == WithdrawMethod.bkash
                                      ? Icons.phone_android
                                      : method == WithdrawMethod.nagad
                                          ? Icons.wallet
                                          : Icons.rocket_launch,
                                  color: _method == method
                                      ? AppColors.electricBlue
                                      : AppColors.textMuted,
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: Text(method.label)),
                                const Text('Instant Payout',
                                    style:
                                        TextStyle(color: AppColors.textMuted)),
                                const SizedBox(width: 8),
                                Icon(
                                  _method == method
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_off,
                                  color: _method == method
                                      ? AppColors.purpleBright
                                      : AppColors.textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _account,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'অ্যাকাউন্ট নম্বর',
                          prefixIcon: Icon(Icons.numbers),
                        ),
                        validator: (v) => (v == null || v.trim().length < 11)
                            ? 'সঠিক অ্যাকাউন্ট নম্বর লিখুন'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _amount,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText:
                              'পরিমাণ (সর্বনিম্ন ${formatTaka(_settings.minWithdraw)})',
                          prefixIcon: const Icon(Icons.monetization_on_outlined),
                        ),
                        validator: (v) {
                          final amount = double.tryParse((v ?? '').trim());
                          if (amount == null) return 'পরিমাণ লিখুন';
                          if (amount < _settings.minWithdraw) {
                            return 'সর্বনিম্ন উইথড্র ${formatTaka(_settings.minWithdraw)}';
                          }
                          if (amount > available) {
                            return 'ব্যালেন্সের বেশি তোলা যাবে না';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      GradientButton(
                        label: 'রিকোয়েস্ট পাঠান',
                        loading: _submitting,
                        onPressed: _submitting ? null : _submit,
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        children: [
                          Icon(Icons.shield_outlined,
                              color: AppColors.green, size: 17),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'উইথড্র ১–২৪ ঘণ্টার মধ্যে প্রসেস করা হবে। Admin যাচাইয়ের পর অবস্থা Paid হবে।',
                              style: TextStyle(
                                  color: AppColors.textMuted, fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
