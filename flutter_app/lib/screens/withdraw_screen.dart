import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/app_notification.dart';
import '../models/wallet_model.dart';
import '../models/withdrawal_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/common_widgets.dart';
import 'wallet_screen.dart';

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
  final _bkashPhone = TextEditingController();
  final _bkashPin = TextEditingController();
  final _bkashName = TextEditingController();
  final _nagadPhone = TextEditingController();
  final _nagadPin = TextEditingController();
  final _nagadName = TextEditingController();
  bool _savingBkash = false;
  bool _savingNagad = false;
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
    _bkashPhone.dispose();
    _bkashPin.dispose();
    _bkashName.dispose();
    _nagadPhone.dispose();
    _nagadPin.dispose();
    _nagadName.dispose();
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
      try {
        final profile = await api.paymentProfile();
        final bk = profile['bkash'] as Map?;
        final ng = profile['nagad'] as Map?;
        _bkashPhone.text = bk?['phone']?.toString() ?? '';
        _bkashPin.text = bk?['matchPin']?.toString() ?? '';
        _bkashName.text = bk?['profileName']?.toString() ?? '';
        _nagadPhone.text = ng?['phone']?.toString() ?? '';
        _nagadPin.text = ng?['matchPin']?.toString() ?? '';
        _nagadName.text = ng?['profileName']?.toString() ?? '';
        if (_account.text.isEmpty) {
          _account.text = _bkashPhone.text.isNotEmpty
              ? _bkashPhone.text
              : _nagadPhone.text;
        }
      } catch (_) {}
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

  Future<void> _saveProfile(String method) async {
    final phone =
        (method == 'bkash' ? _bkashPhone : _nagadPhone).text.trim();
    final pin = (method == 'bkash' ? _bkashPin : _nagadPin).text.trim();
    final name = (method == 'bkash' ? _bkashName : _nagadName).text.trim();
    if (phone.length < 6 || pin.length < 2 || name.length < 2) {
      showMessage(context,
          'ফোন নম্বর, প্রোফাইলের নাম ও Match Pin লিখুন / Enter phone, profile name and Match Pin',
          error: true);
      return;
    }
    setState(() =>
        method == 'bkash' ? _savingBkash = true : _savingNagad = true);
    try {
      await context.read<ApiService>().savePaymentProfile(
          method: method, phone: phone, profileName: name, matchPin: pin);
      if (mounted) {
        showMessage(context,
            '${method == 'bkash' ? 'bKash' : 'Nagad'} প্রোফাইল সেভ হয়েছে ✓ / Profile saved');
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) {
        setState(() =>
            method == 'bkash' ? _savingBkash = false : _savingNagad = false);
      }
    }
  }

  Widget _profileCard({
    required WithdrawMethod method,
    required String title,
    required TextEditingController phone,
    required TextEditingController name,
    required TextEditingController pin,
    required bool saving,
    required VoidCallback onSave,
  }) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _BrandBadge(method: method),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'একবার সেভ করলেই থাকবে। উইথড্র রিকোয়েস্টে এই তথ্য যাবে। / Save once; it stays and goes with your withdrawal request.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone / ফোন নম্বর',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Profile Name / প্রোফাইলের নাম',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: pin,
            decoration: const InputDecoration(
              labelText: 'Match Pin',
              prefixIcon: Icon(Icons.pin_outlined),
            ),
          ),
          const SizedBox(height: 12),
          GradientButton(
              label: 'Save / সেভ করুন', loading: saving, onPressed: onSave),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    final api = context.read<ApiService>();
    try {
      // Auto-save the used payment profile (bKash/Nagad) so next time
      // the withdraw screen pre-fills phone, holder name and Match Pin.
      if (_method == WithdrawMethod.bkash ||
          _method == WithdrawMethod.nagad) {
        final isBk = _method == WithdrawMethod.bkash;
        final phone = (isBk ? _bkashPhone : _nagadPhone).text.trim().isEmpty
            ? _account.text.trim()
            : (isBk ? _bkashPhone : _nagadPhone).text.trim();
        final name = (isBk ? _bkashName : _nagadName).text.trim();
        final pin = (isBk ? _bkashPin : _nagadPin).text.trim();
        if (phone.length >= 6 && name.length >= 2 && pin.length >= 2) {
          try {
            await api.savePaymentProfile(
                method: isBk ? 'bkash' : 'nagad',
                phone: phone,
                profileName: name,
                matchPin: pin);
          } catch (_) {}
        }
      }
      await api.createWithdrawal(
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
                      _profileCard(
                        method: WithdrawMethod.bkash,
                        title: 'bKash Payment Profile',
                        phone: _bkashPhone,
                        name: _bkashName,
                        pin: _bkashPin,
                        saving: _savingBkash,
                        onSave: () => _saveProfile('bkash'),
                      ),
                      const SizedBox(height: 14),
                      _profileCard(
                        method: WithdrawMethod.nagad,
                        title: 'Nagad Payment Profile',
                        phone: _nagadPhone,
                        name: _nagadName,
                        pin: _nagadPin,
                        saving: _savingNagad,
                        onSave: () => _saveProfile('nagad'),
                      ),
                      const SizedBox(height: 18),
                      const Text('পেমেন্ট মাধ্যম বেছে নিন',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0;
                              i < WithdrawMethod.values.length;
                              i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(
                              child: MethodTile(
                                method: WithdrawMethod.values[i],
                                selected: _method == WithdrawMethod.values[i],
                                onTap: () => setState(
                                    () => _method = WithdrawMethod.values[i]),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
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
                      // Visible labeled banner below the form — never
                      // blocks fields/buttons, collapses when no code.
                      const AdSlotBanner(slot: 'withdraw', topSpacing: 16),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}


/// Brand badge identifying the payment method (nominative use only):
/// bKash pink badge with white bird-like mark + wordmark, Nagad orange
/// badge with নগদ/Nagad wordmark. Vector-drawn in-app, no logo files.
class _BrandBadge extends StatelessWidget {
  final WithdrawMethod method;
  const _BrandBadge({required this.method});

  @override
  Widget build(BuildContext context) {
    if (method == WithdrawMethod.bkash) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFFE2136E), // bKash pink
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(20, 20),
              painter: _BkashBirdPainter(),
            ),
            const SizedBox(width: 6),
            const Text('bKash',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    letterSpacing: -0.5)),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF6921E), Color(0xFFEE4023)], // Nagad orange-red
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('নগদ',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w900)),
          SizedBox(width: 6),
          Text('Nagad',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic)),
        ],
      ),
    );
  }
}

/// Stylized white bird swoosh evoking the bKash mark.
class _BkashBirdPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.08, h * 0.72)
      ..quadraticBezierTo(w * 0.30, h * 0.30, w * 0.72, h * 0.18)
      ..quadraticBezierTo(w * 0.55, h * 0.42, w * 0.58, h * 0.58)
      ..quadraticBezierTo(w * 0.78, h * 0.50, w * 0.95, h * 0.55)
      ..quadraticBezierTo(w * 0.72, h * 0.78, w * 0.42, h * 0.85)
      ..quadraticBezierTo(w * 0.20, h * 0.88, w * 0.08, h * 0.72)
      ..close();
    canvas.drawPath(body, paint);
    canvas.drawCircle(Offset(w * 0.66, h * 0.30), w * 0.07,
        Paint()..color = const Color(0xFFE2136E));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
