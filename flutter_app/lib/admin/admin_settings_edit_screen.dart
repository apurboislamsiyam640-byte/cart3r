import 'package:flutter/material.dart';
import '../models/json_num.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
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

  // Task limit (server-enforced rolling window). These numbers are
  // admin-only: the app never displays them to users.
  final _taskLimitCount = TextEditingController();
  final _taskLimitWindowHours = TextEditingController();

  // Content / texts.
  final _homeBanner = TextEditingController();
  final _appNotice = TextEditingController();
  final _supportWhatsapp = TextEditingController();
  final _supportTelegram = TextEditingController();
  final _comingSoon = TextEditingController();

  // In-app update (APK-link distribution): the app shows its update popup
  // when latest_version_code exceeds the installed build's version code.
  final _latestVersionCode = TextEditingController();
  final _latestVersionName = TextEditingController();
  final _updateUrl = TextEditingController();
  final _updateMessage = TextEditingController();
  bool _forceUpdate = false;
  bool _feedEnabled = true;
  bool _feedPushEnabled = true;
  final _feedMaxPostsPerDay = TextEditingController();
  String _appLanguage = 'en';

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
      _taskLimitCount,
      _taskLimitWindowHours,
      _homeBanner,
      _appNotice,
      _supportWhatsapp,
      _supportTelegram,
      _comingSoon,
      _latestVersionCode,
      _latestVersionName,
      _updateUrl,
      _updateMessage,
      _feedMaxPostsPerDay,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _takaFromPaisa(dynamic paisa, double fallbackTaka) {
    final v = toDoubleOrNull(paisa);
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
          (toIntOrNull(s['min_referrals_for_withdraw']) ?? 3).toString();
      _taskLimitCount.text =
          (toIntOrNull(s['task_limit_count']) ?? 30).toString();
      _taskLimitWindowHours.text =
          (toIntOrNull(s['task_limit_window_hours']) ?? 2).toString();
      _homeBanner.text = s['home_banner_text']?.toString() ?? '';
      _appNotice.text = s['app_notice_text']?.toString() ?? '';
      _supportWhatsapp.text = s['support_whatsapp']?.toString() ?? '';
      _supportTelegram.text = s['support_telegram']?.toString() ?? '';
      _comingSoon.text = s['coming_soon_text']?.toString() ??
          context.read<LanguageController>().t('শীঘ্রই আসছে', 'Coming Soon');
      _latestVersionCode.text =
          (toIntOrNull(s['latest_version_code']) ?? 2).toString();
      _latestVersionName.text = s['latest_version_name']?.toString() ?? '1.1.0';
      _updateUrl.text = s['update_url']?.toString() ??
          'https://github.com/apurboislamsiyam640-byte/cart3r/releases/latest/download/CART3R.apk';
      _updateMessage.text = s['update_message']?.toString() ??
          'নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।';
      _forceUpdate =
          s['force_update'] == true || s['force_update']?.toString() == 'true';
      _feedEnabled =
          !(s['feed_enabled'] == false || s['feed_enabled']?.toString() == 'false');
      _feedMaxPostsPerDay.text =
          (toIntOrNull(s['feed_max_posts_per_day']) ?? 5).toString();
      _feedPushEnabled = !(s['feed_push_enabled'] == false ||
          s['feed_push_enabled']?.toString() == 'false');
      _appLanguage = s['app_language']?.toString() == 'bn' ? 'bn' : 'en';
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String? _moneyValidator(String? v) {
    final lang = context.read<LanguageController>();
    final n = double.tryParse((v ?? '').trim());
    if (n == null || n < 0) {
      return lang.t('সঠিক টাকার পরিমাণ দিন (০ বা তার বেশি)',
          'Please enter a valid amount (0 or more)');
    }
    return null;
  }

  String? _countValidator(String? v) {
    final lang = context.read<LanguageController>();
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < 0) {
      return lang.t(
          '০ বা তার বেশি একটি সংখ্যা দিন', 'Please enter a number (0 or more)');
    }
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
        'task_limit_count': int.parse(_taskLimitCount.text.trim()),
        'task_limit_window_hours':
            int.parse(_taskLimitWindowHours.text.trim()),
        'home_banner_text': _homeBanner.text.trim(),
        'app_notice_text': _appNotice.text.trim(),
        'support_whatsapp': _supportWhatsapp.text.trim(),
        'support_telegram': _supportTelegram.text.trim(),
        'coming_soon_text': _comingSoon.text.trim(),
        'latest_version_code': int.parse(_latestVersionCode.text.trim()),
        'latest_version_name': _latestVersionName.text.trim(),
        'update_url': _updateUrl.text.trim(),
        'update_message': _updateMessage.text.trim(),
        'force_update': _forceUpdate,
        'feed_enabled': _feedEnabled,
        'feed_max_posts_per_day': int.parse(_feedMaxPostsPerDay.text.trim()),
        'feed_push_enabled': _feedPushEnabled,
        'app_language': _appLanguage,
      });
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t(
                'সেটিংস সফলভাবে সংরক্ষিত হয়েছে। নতুন মানগুলো অ্যাপ আপডেট ছাড়াই সব ইউজারের অ্যাপে দেখা যাবে।',
                'Settings saved successfully. The new values will appear in every user\'s app without an app update.'));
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
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar:
          AppBar(title: Text(lang.t('সব সেটিংস সম্পাদনা', 'Edit All Settings'))),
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
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                color: AppColors.electricBlue),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                lang.t(
                                    'এখানে যা পরিবর্তন করবেন, তা সার্ভারে সংরক্ষিত হবে এবং অ্যাপ আপডেট ছাড়াই সব ইউজারের অ্যাপে প্রতিফলিত হবে। শুধুমাত্র অ্যাপের ডিজাইন পরিবর্তন বা নতুন ফিচার যোগ করতে নতুন APK প্রয়োজন হবে।',
                                    'Everything you change here is saved on the server and reflected in every user\'s app without an app update. A new APK is needed only to change the app\'s design or add new features.'),
                                style: const TextStyle(height: 1.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      _sectionTitle(lang.t('অর্থের পরিমাণ', 'Amounts')),
                      _moneyField(
                          _welcomeBonus,
                          lang.t('ওয়েলকাম বোনাস', 'Welcome Bonus'),
                          Icons.celebration_outlined),
                      _moneyField(
                          _referralBonus,
                          lang.t('রেফারেল বোনাস (প্রতি রেফারেলে)',
                              'Referral Bonus (per referral)'),
                          Icons.share_outlined),
                      _moneyField(
                          _taskReward,
                          lang.t('ডিফল্ট টাস্ক রিওয়ার্ড', 'Default Task Reward'),
                          Icons.task_alt_outlined),
                      _moneyField(
                          _minWithdraw,
                          lang.t('সর্বনিম্ন উইথড্র', 'Minimum Withdrawal'),
                          Icons.payments_outlined),
                      _moneyField(
                          _dailyBonus,
                          lang.t('ডেইলি বোনাস (০ = বন্ধ)', 'Daily Bonus (0 = off)'),
                          Icons.card_giftcard_outlined),
                      _sectionTitle(lang.t('নিয়ম', 'Rules')),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _minReferrals,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: lang.t(
                                'উইথড্র করতে ন্যূনতম প্রয়োজনীয় রেফারেল সংখ্যা',
                                'Minimum referrals required to withdraw'),
                            prefixIcon:
                                const Icon(Icons.group_add_outlined),
                            suffixText: lang.t('জন', 'people'),
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      _sectionTitle(lang.t('টাস্ক লিমিট', 'Task Limit')),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _taskLimitCount,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: lang.t(
                                'সময়সীমায় সর্বোচ্চ টাস্ক সংখ্যা (০ = লিমিট বন্ধ)',
                                'Max tasks per window (0 = limit off)'),
                            prefixIcon: const Icon(Icons.speed_outlined),
                            helperText: lang.t(
                                'এই সংখ্যা ইউজারদের অ্যাপে কোথাও দেখানো হয় না',
                                'This number is never shown anywhere in the users\' app'),
                            helperMaxLines: 2,
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _taskLimitWindowHours,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: lang.t('লিমিটের সময়সীমা (ঘণ্টা)',
                                'Limit window (hours)'),
                            prefixIcon: const Icon(Icons.timer_outlined),
                            suffixText: lang.t('ঘণ্টা', 'hours'),
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      _sectionTitle(
                          lang.t('কমিউনিটি ফিড ও ভাষা', 'Community Feed & Language')),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(lang.t('কমিউনিটি ফিড চালু', 'Community Feed on')),
                        subtitle: Text(
                            lang.t(
                                'বন্ধ করলে সবার অ্যাপ থেকে ফিড ট্যাব লুকিয়ে যাবে',
                                'Turning it off hides the Feed tab in every app'),
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5)),
                        value: _feedEnabled,
                        onChanged: (v) => setState(() => _feedEnabled = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(lang.t('ফিড পোস্টের নোটিফিকেশন',
                            'Feed post notifications')),
                        subtitle: Text(
                            lang.t(
                                'কেউ ফিডে পোস্ট করলে বাকি সবার মোবাইলে নোটিফিকেশন যাবে',
                                'When someone posts in the feed, everyone else gets a phone notification'),
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5)),
                        value: _feedPushEnabled,
                        onChanged: (v) =>
                            setState(() => _feedPushEnabled = v),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _feedMaxPostsPerDay,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: lang.t(
                                'প্রতিদিন সর্বোচ্চ ফিড পোস্ট (০ = সীমাহীন)',
                                'Max feed posts per day (0 = unlimited)'),
                            prefixIcon: const Icon(Icons.dynamic_feed_outlined),
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: DropdownButtonFormField<String>(
                          value: _appLanguage,
                          decoration: InputDecoration(
                            labelText: lang.t('অ্যাপের ডিফল্ট ভাষা',
                                'Default app language'),
                            prefixIcon: const Icon(Icons.language),
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: 'en', child: Text('English')),
                            DropdownMenuItem(
                                value: 'bn', child: Text('বাংলা')),
                          ],
                          onChanged: (v) =>
                              setState(() => _appLanguage = v ?? 'en'),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Text(
                          lang.t(
                              'এই ভাষা সব ইউজারের অ্যাপে কার্যকর হবে — তবে যারা নিজে Settings থেকে ভাষা বেছে নিয়েছে, তাদের নিজের পছন্দই থাকবে।',
                              'This language applies to every user — except those who already chose their own language in Settings; their choice stays.'),
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 12.5),
                        ),
                      ),
                      _sectionTitle(lang.t('লেখা ও সাপোর্ট', 'Texts & Support')),
                      _textField(
                          _homeBanner,
                          lang.t('হোম ব্যানারের লেখা', 'Home Banner Text'),
                          Icons.campaign_outlined,
                          maxLines: 2,
                          hint: lang.t('খালি রাখলে ব্যানার দেখানো হবে না',
                              'Leave empty to hide the banner')),
                      _textField(
                          _appNotice,
                          lang.t('নোটিশের লেখা', 'Notice Text'),
                          Icons.notifications_outlined,
                          maxLines: 2,
                          hint: lang.t('খালি রাখলে নোটিশ দেখানো হবে না',
                              'Leave empty to hide the notice')),
                      _textField(
                          _supportWhatsapp,
                          lang.t('সাপোর্ট WhatsApp নম্বর', 'Support WhatsApp Number'),
                          Icons.chat_outlined),
                      _textField(
                          _supportTelegram,
                          lang.t('সাপোর্ট Telegram (আইডি/লিংক)',
                              'Support Telegram (ID/link)'),
                          Icons.send_outlined),
                      _textField(
                          _comingSoon,
                          lang.t('“শীঘ্রই আসছে” লেখা', 'Coming Soon Text'),
                          Icons.rocket_launch_outlined),
                      _sectionTitle(lang.t('অ্যাপ আপডেট', 'App Update')),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: TextFormField(
                          controller: _latestVersionCode,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: lang.t('সর্বশেষ ভার্সন কোড',
                                'Latest Version Code'),
                            prefixIcon:
                                const Icon(Icons.system_update_outlined),
                            helperText: lang.t(
                                'ইউজারের ইনস্টল করা ভার্সন কোডের চেয়ে বেশি হলেই আপডেট পপআপ দেখাবে',
                                'Users see the update popup when this is higher than their installed version code'),
                            helperMaxLines: 2,
                          ),
                          validator: _countValidator,
                        ),
                      ),
                      _textField(
                          _latestVersionName,
                          lang.t('সর্বশেষ ভার্সনের নাম', 'Latest Version Name'),
                          Icons.new_releases_outlined,
                          hint: '1.1.0'),
                      _textField(
                          _updateUrl,
                          lang.t('আপডেট APK-এর লিংক (URL)', 'Update APK URL'),
                          Icons.link_outlined),
                      _textField(
                          _updateMessage,
                          lang.t('আপডেট পপআপের লেখা', 'Update Popup Message'),
                          Icons.message_outlined,
                          maxLines: 2),
                      SwitchListTile(
                        value: _forceUpdate,
                        onChanged: (v) => setState(() => _forceUpdate = v),
                        activeColor: AppColors.electricBlue,
                        contentPadding: EdgeInsets.zero,
                        title: Text(lang.t('জোরপূর্বক আপডেট',
                            'Force Update')),
                        subtitle: Text(
                          lang.t(
                              'চালু থাকলে ইউজার আপডেট না করে অ্যাপ ব্যবহার করতে পারবে না',
                              'When on, users cannot dismiss the update popup'),
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 12.5),
                        ),
                      ),
                      const SizedBox(height: 8),
                      GradientButton(
                        label: lang.t('সেভ করুন', 'Save'),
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
