import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: Telegram alert settings.
///
/// The admin types the bot token + chat id here, and they are sent straight
/// to the SERVER (PUT /admin/settings/telegram), which stores and uses them
/// to send app-event alerts (new registration, task submission, withdrawal
/// request, suspicious login). The token is NEVER saved in the app and is
/// never present on regular users' phones — if it were, anyone could
/// extract it from the APK and take over the bot.
class AdminTelegramSettingsScreen extends StatefulWidget {
  const AdminTelegramSettingsScreen({super.key});

  @override
  State<AdminTelegramSettingsScreen> createState() =>
      _AdminTelegramSettingsScreenState();
}

class _AdminTelegramSettingsScreenState
    extends State<AdminTelegramSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _token = TextEditingController();
  final _chatId = TextEditingController();
  bool _saving = false;
  bool _obscure = true;

  // Channel-join gate fields (saved via PUT /admin/settings raw keys).
  final _channelUsername = TextEditingController();
  final _channelUrl = TextEditingController();
  final _botUsername = TextEditingController();
  bool _gateEnabled = true;
  bool _savingGate = false;
  bool _webhookBusy = false;

  @override
  void initState() {
    super.initState();
    _loadGateSettings();
  }

  @override
  void dispose() {
    _token.dispose();
    _chatId.dispose();
    _channelUsername.dispose();
    _channelUrl.dispose();
    _botUsername.dispose();
    super.dispose();
  }

  Future<void> _loadGateSettings() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      setState(() {
        _channelUsername.text =
            s['telegram_channel_username']?.toString() ?? '';
        _channelUrl.text = s['telegram_channel_url']?.toString() ?? '';
        _botUsername.text = s['telegram_bot_username']?.toString() ?? '';
        final g = s['telegram_gate_enabled'];
        _gateEnabled = g == true || g?.toString() == 'true';
      });
    } catch (_) {
      // Leave the defaults; saving still works.
    }
  }

  Future<void> _saveGate() async {
    setState(() => _savingGate = true);
    try {
      await context.read<ApiService>().adminUpdateSettings({
        'telegram_gate_enabled': _gateEnabled,
        'telegram_channel_username': _channelUsername.text.trim(),
        'telegram_channel_url': _channelUrl.text.trim(),
        'telegram_bot_username': _botUsername.text.trim(),
      });
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t('জয়েন গেটের সেটিংস সেভ হয়েছে।',
                'Join gate settings saved.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _savingGate = false);
    }
  }

  Future<void> _setupWebhook() async {
    setState(() => _webhookBusy = true);
    try {
      await context.read<ApiService>().adminSetupTelegramWebhook();
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t(
                'Webhook চালু হয়েছে — এখন থেকে বটে Start করলে ইউজারের Telegram অ্যাকাউন্ট যুক্ত হবে।',
                'Webhook is active — users pressing Start in the bot will now get linked.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _webhookBusy = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminSaveTelegramSettings(
            botToken: _token.text.trim(),
            chatId: _chatId.text.trim(),
          );
      if (mounted) {
        // Clear the form immediately — the token must not linger in the app.
        _token.clear();
        _chatId.clear();
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t(
                'Telegram সেটিংস সার্ভারে সংরক্ষিত হয়েছে। এখন থেকে অ্যাপের সব গুরুত্বপূর্ণ খবর আপনার Telegram-এ পাঠানো হবে।',
                'Telegram settings have been saved on the server. Important app updates will now be sent to your Telegram.'));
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
      appBar: AppBar(title: Text(lang.t('Telegram সেটিংস', 'Telegram Settings'))),
      body: SafeArea(
        child: SingleChildScrollView(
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
                              'এখানে দেওয়া Bot Token ও Chat ID শুধুমাত্র সার্ভারে সংরক্ষিত হবে — অ্যাপে বা কোনো ইউজারের ফোনে থাকবে না। নতুন রেজিস্ট্রেশন, টাস্ক জমা, উইথড্র অনুরোধ ও সন্দেহজনক লগইনের খবর সার্ভার থেকে সরাসরি আপনার Telegram-এ পাঠানো হবে।',
                              'The Bot Token and Chat ID you enter here are stored only on the server — never in the app or on any user\'s phone. News of new registrations, task submissions, withdrawal requests and suspicious logins will be sent from the server directly to your Telegram.'),
                          style: const TextStyle(height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: _token,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'Telegram Bot Token',
                    prefixIcon: const Icon(Icons.key_outlined),
                    suffixIcon: IconButton(
                      icon: Icon(
                          _obscure ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? lang.t('Bot Token দিন', 'Please enter the Bot Token')
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _chatId,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Telegram Chat ID',
                    prefixIcon: Icon(Icons.chat_outlined),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? lang.t('Chat ID দিন', 'Please enter the Chat ID')
                      : null,
                ),
                const SizedBox(height: 22),
                GradientButton(
                  label: lang.t('সার্ভারে সেভ করুন', 'Save to Server'),
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
                const SizedBox(height: 30),
                const Divider(color: Colors.white12),
                const SizedBox(height: 18),
                Text(
                  lang.t('চ্যানেল জয়েন গেট', 'Channel Join Gate'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  lang.t(
                      'গেট চালু থাকলে সাধারণ ইউজারকে অ্যাপে ঢোকার আগে এই চ্যানেলে জয়েন করে সার্ভার-যাচাই পাস করতে হবে (Admin-এর জন্য লাগবে না)। বটটিকে অবশ্যই চ্যানেলের Admin করে রাখতে হবে, নইলে যাচাই কাজ করবে না।',
                      'While the gate is on, regular users must join this channel and pass the server-side verification before entering the app (admins are exempt). The bot must be an admin of the channel, otherwise verification cannot work.'),
                  style: const TextStyle(
                      color: AppColors.textMuted, height: 1.5, fontSize: 13),
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(lang.t('জয়েন গেট চালু', 'Join gate enabled')),
                  value: _gateEnabled,
                  activeColor: AppColors.electricBlue,
                  onChanged: (v) => setState(() => _gateEnabled = v),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _channelUsername,
                  decoration: const InputDecoration(
                    labelText: 'Channel Username (without @)',
                    prefixIcon: Icon(Icons.campaign_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _channelUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Channel URL',
                    prefixIcon: Icon(Icons.link_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _botUsername,
                  decoration: const InputDecoration(
                    labelText: 'Bot Username (without @)',
                    prefixIcon: Icon(Icons.smart_toy_outlined),
                  ),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  label: lang.t('গেট সেটিংস সেভ করুন', 'Save Gate Settings'),
                  loading: _savingGate,
                  onPressed: _savingGate ? null : _saveGate,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _webhookBusy ? null : _setupWebhook,
                    icon: _webhookBusy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : const Icon(Icons.webhook_outlined, size: 19),
                    label: Text(lang.t('Webhook চালু করুন', 'Activate Webhook'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: AppColors.electricBlue),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  lang.t(
                      'Bot Token সেভ করার পর একবার Webhook চালু করুন — তাহলেই বটে Start করলে ইউজারের অ্যাকাউন্ট যুক্ত হবে।',
                      'After saving the Bot Token, activate the webhook once — that is what links a user\'s account when they press Start in the bot.'),
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12.5, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
