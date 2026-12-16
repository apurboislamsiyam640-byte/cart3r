import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import 'common_widgets.dart';

/// Telegram contact button. The username is never displayed — tapping
/// opens the chat externally.
class TelegramContactButton extends StatelessWidget {
  const TelegramContactButton({super.key});

  Future<void> _open(BuildContext context) async {
    final lang = context.read<LanguageController>();
    final ok = await launchUrl(Uri.parse('https://t.me/SIYAMTamu'),
        mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      showMessage(
          context,
          lang.t('Telegram খোলা যায়নি। আবার চেষ্টা করুন।',
              'Could not open Telegram. Please try again.'),
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    const telegramBlue = Color(0xFF229ED9);
    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: telegramBlue.withOpacity(0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: telegramBlue.withOpacity(0.45)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                  color: telegramBlue, shape: BoxShape.circle),
              child: const Icon(Icons.send, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                lang.t('Telegram-এ মেসেজ করুন', 'Message on Telegram'),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            ),
            const Icon(Icons.open_in_new, color: telegramBlue, size: 17),
          ],
        ),
      ),
    );
  }
}
