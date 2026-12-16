import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: Browser section setup (browser_enabled / browser_url /
/// browser_title, saved on the server via PUT /admin/settings).
///
/// When enabled with a URL, every user's Home shows a Browser card
/// with this title; tapping opens the page in an in-app WebView.
/// No app credentials are shared with the page.
class AdminBrowserScreen extends StatefulWidget {
  const AdminBrowserScreen({super.key});

  @override
  State<AdminBrowserScreen> createState() => _AdminBrowserScreenState();
}

class _AdminBrowserScreenState extends State<AdminBrowserScreen> {
  bool _enabled = false;
  bool _saving = false;
  final _url = TextEditingController();
  final _title = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _url.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      setState(() {
        _enabled = s['browser_enabled'] == true ||
            s['browser_enabled']?.toString() == 'true';
        _url.text = s['browser_url']?.toString() ?? '';
        _title.text = s['browser_title']?.toString() ?? '';
      });
    } catch (_) {
      // Leave defaults; saving still works.
    }
  }

  Future<void> _save() async {
    final lang = context.read<LanguageController>();
    final url = _url.text.trim();
    if (_enabled &&
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      showMessage(
          context,
          lang.t(
              'ব্রাউজার চালু করতে http:// বা https:// দিয়ে শুরু হওয়া লিংক দিন।',
              'To enable the Browser, enter a link starting with http:// or https://.'),
          error: true);
      return;
    }
    if (url.isNotEmpty &&
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      showMessage(
          context,
          lang.t('লিংক http:// বা https:// দিয়ে শুরু হতে হবে।',
              'The link must start with http:// or https://.'),
          error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminUpdateSettings({
        'browser_enabled': _enabled,
        'browser_url': url,
        'browser_title': _title.text.trim(),
      });
      if (mounted) {
        showMessage(
            context,
            lang.t(
                'ব্রাউজার সেকশনের সেটিংস সেভ হয়েছে — এখন থেকে সবার হোমে এভাবেই দেখাবে।',
                'Browser section saved — Home will now show it this way for everyone.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('ব্রাউজার সেকশন', 'Browser Section'))),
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
                    Icon(Icons.language_outlined,
                        color: AppColors.electricBlue),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        lang.t(
                            'চালু থাকলে সবার হোমে এই নামের একটি ব্রাউজার কার্ড দেখাবে। কার্ডে চাপ দিলে লিংকটি অ্যাপের ভেতরের ব্রাউজারে খুলবে (পেছনে/সামনে/রিফ্রেশসহ)। অ্যাপের পাসওয়ার্ড বা কোনো তথ্য ওই পেজে পাঠানো হয় না।',
                            'When on, everyone\'s Home shows a Browser card with this title. Tapping it opens the link in an in-app browser (back/forward/refresh). No app password or data is ever sent to that page.'),
                        style: const TextStyle(height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                    lang.t('ব্রাউজার সেকশন চালু', 'Browser section enabled')),
                subtitle: Text(lang.t(
                    'বন্ধ থাকলে হোমে ব্রাউজার কার্ড দেখাবে না।',
                    'When off, no Browser card appears on Home.')),
                value: _enabled,
                activeColor: AppColors.electricBlue,
                onChanged: (v) => setState(() => _enabled = v),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _title,
                decoration: InputDecoration(
                  labelText: lang.t('কার্ডের নাম (শিরোনাম)', 'Card title'),
                  hintText:
                      lang.t('যেমন: আমাদের ওয়েবসাইট', 'e.g. Our Website'),
                  prefixIcon: const Icon(Icons.title_outlined),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _url,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText:
                      lang.t('ওয়েবসাইটের লিংক (URL)', 'Website link (URL)'),
                  hintText: 'https://example.com',
                  prefixIcon: const Icon(Icons.link_outlined),
                ),
              ),
              const SizedBox(height: 22),
              GradientButton(
                label: lang.t('সেভ করুন', 'Save'),
                loading: _saving,
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
