import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: edit almost everything about the app from the panel — no app
/// update needed. Money amounts, referral/withdraw rules and the app's
/// banner / notice / support / Coming Soon texts are stored on the SERVER
/// (PUT /admin/settings) and the app reads them back via GET /settings.
///
/// Only design, layout and brand-new features need a new APK — everything
/// on this screen takes effect as soon as it is saved.
class AdminSettingsEditScreen extends StatefulWidget {
  const AdminSettingsEditScreen({super.key});

  @override
  State<AdminSettingsEditScreen> createState() =>
      _AdminSettingsEditScreenState();
}

class _AdminSettingsEditScreenState extends State<AdminSettingsEditScreen> {
  final _formKey = GlobalKey<FormState>();

  // Money (taka, typed by the admin; the server stores paisa).
  final _welcomeBonus = TextEditingController();
  final _referralBonus = TextEditingController();
  final _taskReward = TextEditingController();
  final _minWithdraw = TextEditingController();
  final _dailyBonus = TextEditingController();

  // Rules.
  final _minReferrals = TextEditingController();

  // Content / texts.
  final _homeBanner = TextEditingController();
  final _appNotice = TextEditingController();
  final _supportWhatsapp = TextEditingController();
  final _supportTelegram = TextEditingController();
  final _comingSoon = TextEditingController();

  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _welcomeBonus,
      _referralBonus,
      _taskReward,
      _minWithdraw,
      _dailyBonus,
      _minReferrals,
      _homeBanner,
      _appNotice,
      _supportWhatsapp,
      _supportTelegram,
      _comingSoon,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _takaFromPaisa(dynamic paisa, double fallbackTaka) {
    final v = (paisa as num?)?.toDouble();
    final taka = v == null ? fallbackTaka : v / 100;
    return taka == taka.roundToDouble()
        ? taka.toInt().toString()
        : taka.toString();
  }

  Future<void> _load() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      _welcomeBonus.text = _takaFromPaisa(s['welcome_bonus_paisa'], 50);
      _referralBonus.text = _takaFromPaisa(s['referral_bonus_paisa'], 20);
      _taskReward.text = _takaFromPaisa(s['default_task_reward_paisa'], 10);
      _minWithdraw.text = _takaFromPaisa(s['min_withdraw_paisa'], 200);
      _dailyBonus.text = _takaFromPaisa(s['daily_bonus_paisa'], 0);
      _minReferrals.text =
          ((s['min_referrals_for_withdraw'] as num?)?.toInt() ?? 3).toString();
      _homeBanner.text = s['home_banner_text']?.toString() ?? '';
      _appNotice.text = s['app_notice_text']?.toString() ?? '';
      _supportWhatsapp.text = s['support_whatsapp']?.toString() ?? '';
      _supportTelegram.text = s['support_telegram']?.toString() ?? '';
      _comingSoon.text = s['coming_soon_text']?.toString() ?? 'শীঘ্রই আসছে';
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _moneyValidator(String? v) {
    final n = double.tryParse((v ?? '').trim());
    if (n == null || n < 0) return 'সঠিক টাকার পরিমাণ দিন (০ বা তার বেশি)';
    return null;
  }

  String? _countValidator(String? v) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < 0) return '০ বা তার বেশি একটি সংখ্যা দিন';
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminUpdateSettings({
        'welcome_bonus': double.parse(_welcomeBonus.text.trim()),
        'referral_bonus': double.parse(_referralBonus.text.trim()),
        'default_task_reward': double.parse(_taskReward.text.trim()),
        'min_withdraw': double.parse(_minWithdraw.text.trim()),
        'daily_bonus': double.parse(_dailyBonus.text.trim()),
        'min_referrals_for_withdraw': int.parse(_minReferrals.text.trim()),
        'home_banner_text': _homeBanner.text.trim(),
        'app_notice_text': _appNotice.text.trim(),
        'support_whatsapp': _supportWhatsapp.text.trim(),
        'support_telegram': _supportTelegram.text.trim(),
        'coming_soon_text': _comingSoon.text.trim(),
      });
      if (mounted) {
        showMessage(context,
            'সেটিংস সেভ হয়েছে। অ্যাপ আপডেট ছাড়াই সবার অ্যাপে নতুন মান দেখাবে।');
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _moneyField(TextEditingController c, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixText: '৳',
        ),
        validator: _moneyValidator,
      ),
    );
  }

  Widget _textField(
    TextEditingController c,
    String label,
    IconData icon, {
    int maxLines = 1,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: c,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Text(text,
          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('সব সেটিংস এডিট')),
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
                      const GlassCard(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                color: AppColors.electricBlue),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'এখানে যা বদলাবেন, তা সার্ভারে সেভ হবে এবং অ্যাপ '
                                'আপডেট ছাড়াই সব ইউজারের অ্যাপে বদলে যাবে। শুধু '
                                'অ্যাপের ডিজাইন বা নতুন ফিচার বদলাতে নতুন APK লাগবে।',
                                style: TextStyle(height: 1.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _sectionTitle('টাকার অঙ্ক'),
                      _moneyField(_welcomeBonus, 'ওয়েলকাম বোনাস',
                          Icons.celebration_outlined),
                      _moneyField(_referralBonus, 'রেফারেল বোনাস (প্রতি রেফারে)',
                          Icons.share_outlined),
                      _moneyField(_taskReward, 'ডিফল্ট টাস্ক রিওয়ার্ড',
                          Icons.task_alt_outlined),
                      _moneyField(_minWithdraw, 'সর্বনিম্ন উইথড্র',
                          Icons.payments_outlined),
                      _moneyField(_dailyBonus, 'ডেইলি বোনাস (০ = বন্ধ)',
                          Icons.card_giftcard_outlined),
                      _sectionTitle('নিয়ম'),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _minReferrals,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'উইথড্র করতে কমপক্ষে কতজন রেফার লাগবে',
                            prefixIcon: Icon(Icons.group_add_outlined),
                            suffixText: 'জন',
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      _sectionTitle('লেখা ও সাপোর্ট'),
                      _textField(_homeBanner, 'Home ব্যানারের লেখা',
                          Icons.campaign_outlined,
                          maxLines: 2, hint: 'খালি রাখলে ব্যানার দেখাবে না'),
                      _textField(_appNotice, 'নোটিশের লেখা',
                          Icons.notifications_outlined,
                          maxLines: 2, hint: 'খালি রাখলে নোটিশ দেখাবে না'),
                      _textField(_supportWhatsapp, 'সাপোর্ট WhatsApp নম্বর',
                          Icons.chat_outlined),
                      _textField(_supportTelegram, 'সাপোর্ট Telegram (আইডি/লিংক)',
                          Icons.send_outlined),
                      _textField(_comingSoon, 'Coming Soon লেখা',
                          Icons.rocket_launch_outlined),
                      const SizedBox(height: 8),
                      GradientButton(
                        label: 'সেভ করুন',
                        loading: _saving,
                        onPressed: _saving ? null : _save,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
