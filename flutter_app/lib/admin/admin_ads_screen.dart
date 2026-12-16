import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: Adsterra ads setup.
///
/// The owner pastes his Adsterra codes/links here; they are saved on the
/// SERVER (PUT /admin/settings) and served to every app via GET /settings,
/// so ads can be changed or switched off without an app update.
///
/// What the owner can place — all VISIBLE, legitimate advertising:
///   * Banner/native codes in four fixed slots (Home, Tasks, Wallet,
///     Profile) — these count as impressions when users see them.
///   * Up to three Direct Links, shown on Home as clearly-labeled
///     sponsored cards that users tap voluntarily.
///   * A sponsored break: a visible full-screen sponsored page at natural
///     break points (app open / after a task submit) with a "বিজ্ঞাপন"
///     label and a close button, capped per day.
/// Nothing is hidden and nothing is auto-clicked — hidden or forced
/// clicks would be ad fraud and would get the Adsterra account banned.
class AdminAdsScreen extends StatefulWidget {
  const AdminAdsScreen({super.key});

  @override
  State<AdminAdsScreen> createState() => _AdminAdsScreenState();
}

class _AdminAdsScreenState extends State<AdminAdsScreen> {
  bool _adsEnabled = false;
  bool _breakEnabled = false;
  bool _saving = false;

  /// Per-section banner switches (ad_section_<slot>_enabled).
  /// Default ON until the server answer lands.
  final Map<String, bool> _sections = {
    for (final slot in _slotOrder) slot: true,
  };

  static const List<String> _slotOrder = [
    'home',
    'home2',
    'tasks',
    'task_details',
    'wallet',
    'withdraw',
    'profile',
    'feed',
  ];

  final _homeCode = TextEditingController();
  final _tasksCode = TextEditingController();
  final _walletCode = TextEditingController();
  final _profileCode = TextEditingController();
  final _home2Code = TextEditingController();
  final _taskDetailsCode = TextEditingController();
  final _withdrawCode = TextEditingController();
  final _feedCode = TextEditingController();
  final _direct1Title = TextEditingController();
  final _direct1Url = TextEditingController();
  final _direct2Title = TextEditingController();
  final _direct2Url = TextEditingController();
  final _direct3Title = TextEditingController();
  final _direct3Url = TextEditingController();
  final _breakUrl = TextEditingController();
  final _breakMax = TextEditingController(text: '1');
  final _dailyLimit = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [
      _homeCode,
      _home2Code,
      _tasksCode,
      _taskDetailsCode,
      _walletCode,
      _withdrawCode,
      _profileCode,
      _feedCode,
      _direct1Title,
      _direct1Url,
      _direct2Title,
      _direct2Url,
      _direct3Title,
      _direct3Url,
      _breakUrl,
      _breakMax,
      _dailyLimit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      String text(String key) => s[key]?.toString() ?? '';
      bool flag(String key) => s[key] == true || s[key]?.toString() == 'true';
      setState(() {
        _adsEnabled = flag('ads_enabled');
        _breakEnabled = flag('ad_break_enabled');
        _homeCode.text = text('ad_banner_home_code');
        _tasksCode.text = text('ad_banner_tasks_code');
        _walletCode.text = text('ad_banner_wallet_code');
        _profileCode.text = text('ad_banner_profile_code');
        _home2Code.text = text('ad_banner_home2_code');
        _taskDetailsCode.text = text('ad_banner_task_details_code');
        _withdrawCode.text = text('ad_banner_withdraw_code');
        _feedCode.text = text('ad_banner_feed_code');
        _direct1Title.text = text('ad_direct_1_title');
        _direct1Url.text = text('ad_direct_1_url');
        _direct2Title.text = text('ad_direct_2_title');
        _direct2Url.text = text('ad_direct_2_url');
        _direct3Title.text = text('ad_direct_3_title');
        _direct3Url.text = text('ad_direct_3_url');
        _breakUrl.text = text('ad_break_url');
        final max = s['ad_break_max_per_day'];
        if (max != null) _breakMax.text = max.toString();
        for (final slot in _slotOrder) {
          final v = s['ad_section_${slot}_enabled'];
          // Missing key (older server) = section on.
          _sections[slot] = v == null || v == true || v.toString() == 'true';
        }
        final limit = s['ad_daily_limit'];
        if (limit != null) _dailyLimit.text = limit.toString();
      });
    } catch (_) {
      // Leave the defaults; saving still works.
    }
  }

  bool _isValidUrl(String v) {
    final t = v.trim();
    return t.isEmpty || t.startsWith('http://') || t.startsWith('https://');
  }

  Future<void> _save() async {
    final lang = context.read<LanguageController>();
    // Client-side validation (the server validates again).
    final urls = <String, TextEditingController>{
      'Direct Link ১': _direct1Url,
      'Direct Link ২': _direct2Url,
      'Direct Link ৩': _direct3Url,
      'স্পনসরড বিরতির লিংক': _breakUrl,
    };
    for (final entry in urls.entries) {
      if (!_isValidUrl(entry.value.text)) {
        showMessage(
            context,
            lang.t(
                '${entry.key} — লিংক http:// বা https:// দিয়ে শুরু হতে হবে।',
                '${entry.key} — the link must start with http:// or https://.'),
            error: true);
        return;
      }
    }
    final codes = <String, TextEditingController>{
      'হোম': _homeCode,
      'টাস্ক': _tasksCode,
      'ওয়ালেট': _walletCode,
      'প্রোফাইল': _profileCode,
      'হোম নিচে': _home2Code,
      'টাস্ক শুরু': _taskDetailsCode,
      'উইথড্র': _withdrawCode,
      'ফিড': _feedCode,
    };
    for (final entry in codes.entries) {
      if (entry.value.text.length > 20000) {
        showMessage(
            context,
            lang.t('${entry.key} ব্যানার কোড খুব বড় (সর্বোচ্চ ২০০০০ অক্ষর)।',
                'The ${entry.key} banner code is too long (max 20000 characters).'),
            error: true);
        return;
      }
    }
    final dailyLimitText = _dailyLimit.text.trim();
    final dailyLimit =
        dailyLimitText.isEmpty ? 0 : int.tryParse(dailyLimitText);
    if (dailyLimit == null || dailyLimit < 0) {
      showMessage(
          context,
          lang.t(
              'প্রতিদিনের ব্যানার লিমিট ০ বা তার বেশি হতে হবে (০ = সীমাহীন)।',
              'The daily banner limit must be 0 or more (0 = unlimited).'),
          error: true);
      return;
    }
    final maxPerDay = int.tryParse(_breakMax.text.trim());
    if (maxPerDay == null || maxPerDay < 0 || maxPerDay > 10) {
      showMessage(
          context,
          lang.t('স্পনসরড বিরতি দিনে ০ থেকে ১০ বারের মধ্যে হতে হবে।',
              'The sponsored break must be between 0 and 10 times per day.'),
          error: true);
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminUpdateSettings({
        'ads_enabled': _adsEnabled,
        'ad_banner_home_code': _homeCode.text.trim(),
        'ad_banner_tasks_code': _tasksCode.text.trim(),
        'ad_banner_wallet_code': _walletCode.text.trim(),
        'ad_banner_profile_code': _profileCode.text.trim(),
        'ad_banner_home2_code': _home2Code.text.trim(),
        'ad_banner_task_details_code': _taskDetailsCode.text.trim(),
        'ad_banner_withdraw_code': _withdrawCode.text.trim(),
        'ad_banner_feed_code': _feedCode.text.trim(),
        'ad_direct_1_title': _direct1Title.text.trim(),
        'ad_direct_1_url': _direct1Url.text.trim(),
        'ad_direct_2_title': _direct2Title.text.trim(),
        'ad_direct_2_url': _direct2Url.text.trim(),
        'ad_direct_3_title': _direct3Title.text.trim(),
        'ad_direct_3_url': _direct3Url.text.trim(),
        'ad_break_enabled': _breakEnabled,
        'ad_break_url': _breakUrl.text.trim(),
        'ad_break_max_per_day': maxPerDay,
        'ad_daily_limit': dailyLimit,
        for (final slot in _slotOrder)
          'ad_section_${slot}_enabled': _sections[slot] ?? true,
      });
      if (mounted) {
        showMessage(
            context,
            lang.t(
                'বিজ্ঞাপনের সেটিংস সেভ হয়েছে — এখন থেকে সব ইউজারের অ্যাপে এভাবেই দেখাবে।',
                'Ad settings saved — all users will now see ads this way.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// One banner section: its own on/off switch + code field in a card,
  /// so the owner can silence a single screen without touching others.
  Widget _slotCard(String slot, TextEditingController controller, String title,
      String subtitle, LanguageController lang) {
    final on = _sections[slot] ?? true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
        borderColor: on ? null : Colors.white.withOpacity(0.06),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(subtitle),
              value: on,
              activeColor: AppColors.electricBlue,
              onChanged: (v) => setState(() => _sections[slot] = v),
            ),
            AnimatedOpacity(
              opacity: on ? 1 : 0.45,
              duration: const Duration(milliseconds: 200),
              child:
                  _codeField(controller, lang.t('ব্যানার কোড', 'Banner code')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _codeField(TextEditingController controller, String label) {
    return TextFormField(
      controller: controller,
      maxLines: 5,
      minLines: 3,
      style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: true,
        prefixIcon: const Icon(Icons.code_outlined),
        hintText: 'Adsterra থেকে কপি করা কোড এখানে পেস্ট করুন',
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(text,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('বিজ্ঞাপন (Ads)', 'Ads'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: AppColors.electricBlue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        lang.t(
                            'Adsterra থেকে Banner / Native Banner কোড কপি করে নিচের জায়গাগুলোতে পেস্ট করুন। Popunder কোড অ্যাপে ঠিকমতো কাজ করে না — ওটা ব্যবহার করবেন না। Direct Link গুলো হোমে "স্পনসরড অফার" কার্ড হিসেবে দেখাবে; ইউজার নিজে চাপ দিলে লিংক খুলবে। স্পনসরড বিরতি হলো চোখে দেখা যায় এমন পুরো পর্দার বিজ্ঞাপন — উপরে "বিজ্ঞাপন" লেখা ও বন্ধ করার (✕) বাটন থাকে।',
                            'Copy Banner / Native Banner codes from Adsterra and paste them into the slots below. Popunder codes do not work properly inside an app — do not use them. Direct Links appear on Home as "Sponsored Offer" cards; the link opens only when a user taps one. The sponsored break is a visible full-screen ad with an "Advertisement" label and a close (✕) button.'),
                        style: const TextStyle(height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(lang.t(
                    'বিজ্ঞাপন চালু (সব জায়গায়)', 'Ads enabled (everywhere)')),
                subtitle: Text(lang.t(
                    'বন্ধ থাকলে কোনো বিজ্ঞাপনই দেখাবে না, কোড বসানো থাকলেও না।',
                    'When off, no ad is shown anywhere, even if codes are saved.')),
                value: _adsEnabled,
                activeColor: AppColors.electricBlue,
                onChanged: (v) => setState(() => _adsEnabled = v),
              ),
              const Divider(color: Colors.white12),
              const SizedBox(height: 8),
              _sectionTitle(lang.t(
                  'ব্যানার অ্যাড — সেকশন অনুযায়ী', 'Banner Ads — by Section')),
              Text(
                lang.t(
                    'প্রতিটি সেকশন আলাদা করে চালু/বন্ধ করা যায়। সেকশন বন্ধ থাকলে সেখানে ব্যানার দেখাবে না, কোড বসানো থাকলেও না।',
                    'Each section can be switched on/off separately. A switched-off section shows no banner, even if a code is saved.'),
                style:
                    const TextStyle(color: AppColors.textMuted, height: 1.45),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _dailyLimit,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: lang.t(
                      'প্রতিদিন প্রতি ডিভাইসে সর্বোচ্চ ব্যানার (০ = সীমাহীন)',
                      'Max banners per device per day (0 = unlimited)'),
                  helperText: lang.t(
                      'যেকোনো সংখ্যা দেওয়া যায়। লিমিট শেষ হলে সেদিন আর ব্যানার দেখাবে না।',
                      'Any number works. Once the limit is reached, no more banners that day.'),
                  prefixIcon: const Icon(Icons.speed_outlined),
                ),
              ),
              const SizedBox(height: 16),
              _slotCard(
                  'home',
                  _homeCode,
                  lang.t('হোম (মাঝখানে)', 'Home (middle)'),
                  lang.t('ড্যাশবোর্ডের মাঝখানে দেখায়',
                      'Shows in the middle of the dashboard'),
                  lang),
              _slotCard(
                  'home2',
                  _home2Code,
                  lang.t('হোম (নিচে)', 'Home (bottom)'),
                  lang.t('ড্যাশবোর্ডের একদম নিচে দেখায়',
                      'Shows at the very bottom of the dashboard'),
                  lang),
              _slotCard(
                  'tasks',
                  _tasksCode,
                  lang.t('টাস্ক পেজ', 'Tasks page'),
                  lang.t('টাস্কের তালিকায় দেখায়', 'Shows in the task list'),
                  lang),
              _slotCard(
                  'task_details',
                  _taskDetailsCode,
                  lang.t('টাস্ক শুরু করার আগে', 'Before a task'),
                  lang.t('খালি থাকলে টাস্ক পেজের কোড চলবে',
                      'Empty = uses the Tasks code'),
                  lang),
              _slotCard(
                  'wallet',
                  _walletCode,
                  lang.t('ওয়ালেট', 'Wallet'),
                  lang.t('ওয়ালেট পেজে দেখায়', 'Shows on the Wallet page'),
                  lang),
              _slotCard(
                  'withdraw',
                  _withdrawCode,
                  lang.t('উইথড্র', 'Withdraw'),
                  lang.t('খালি থাকলে ওয়ালেটের কোড চলবে',
                      'Empty = uses the Wallet code'),
                  lang),
              _slotCard(
                  'profile',
                  _profileCode,
                  lang.t('প্রোফাইল', 'Profile'),
                  lang.t('প্রোফাইল পেজে দেখায়', 'Shows on the Profile page'),
                  lang),
              _slotCard(
                  'feed',
                  _feedCode,
                  lang.t('ফিড', 'Feed'),
                  lang.t('খালি থাকলে হোমের কোড চলবে',
                      'Empty = uses the Home code'),
                  lang),
              const SizedBox(height: 10),
              // Direct Links are a DIFFERENT thing from banner codes:
              // clearly separated card so the two are never confused.
              GlassCard(
                borderColor: AppColors.orange.withOpacity(0.45),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.link_outlined, color: AppColors.orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        lang.t(
                            'নিচের Direct Link ব্যানার কোড নয় — এগুলো হোমে আলাদা "স্পনসরড অফার" কার্ড হিসেবে দেখায়। ইউজার নিজে কার্ডে চাপ দিলেই লিংক খোলে; জোর করে ক্লিক বা পপআপ হয় না।',
                            'The Direct Links below are NOT banner codes — they appear on Home as separate "Sponsored Offer" cards. A link opens only when a user taps a card; there are no forced clicks or popups.'),
                        style: const TextStyle(height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionTitle(lang.t('Direct Link — স্পনসরড কার্ড (হোমে)',
                  'Direct Links — Sponsored Cards (Home)')),
              for (final (i, title, url) in [
                (1, _direct1Title, _direct1Url),
                (2, _direct2Title, _direct2Url),
                (3, _direct3Title, _direct3Url),
              ]) ...[
                TextFormField(
                  controller: title,
                  decoration: InputDecoration(
                    labelText: lang.t('কার্ড $i — নাম', 'Card $i — title'),
                    prefixIcon: const Icon(Icons.title_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: url,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: lang.t(
                        'কার্ড $i — Direct Link', 'Card $i — Direct Link'),
                    prefixIcon: const Icon(Icons.link_outlined),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              const Divider(color: Colors.white12),
              const SizedBox(height: 8),
              _sectionTitle(lang.t('স্পনসরড বিরতি', 'Sponsored Break')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                    lang.t('স্পনসরড বিরতি চালু', 'Sponsored break enabled')),
                subtitle: Text(lang.t(
                    'অ্যাপ খোলার সময় ও টাস্ক জমা দেওয়ার পর — স্বাভাবিক বিরতিতে পুরো পর্দায় দেখাবে।',
                    'Shown at natural break points — app open and after a task submission.')),
                value: _breakEnabled,
                activeColor: AppColors.electricBlue,
                onChanged: (v) => setState(() => _breakEnabled = v),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _breakUrl,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: lang.t('বিরতির লিংক (সাধারণত Direct Link)',
                      'Break link (usually a Direct Link)'),
                  prefixIcon: const Icon(Icons.link_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _breakMax,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: lang.t('দিনে সর্বোচ্চ কয়বার দেখাবে (০–১০)',
                      'Max times per day (0–10)'),
                  prefixIcon: const Icon(Icons.repeat_outlined),
                ),
              ),
              const SizedBox(height: 22),
              GradientButton(
                label: lang.t('সেভ করুন', 'Save'),
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
