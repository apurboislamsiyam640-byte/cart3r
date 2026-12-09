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

  @override
  void dispose() {
    _token.dispose();
    _chatId.dispose();
    super.dispose();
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
                      const Icon(Icons.info_outline,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
