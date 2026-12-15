import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../models/app_notification.dart';

/// Sends CART3R's own app alerts (new task, task approved/rejected,
/// balance/referral bonus, withdrawal approved/rejected and
/// announcements) to the Telegram bot the user connected in Settings.
///
/// The bot token and chat ID never leave the phone except to Telegram
/// itself: they are read from secure storage and are not sent to the
/// CART3R server or to any admin. This service never reads or forwards
/// phone SMS.
class TelegramAlerts {
  TelegramAlerts._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();
  static const String _sentIdsKey = 'telegram_alerts_sent_ids';
  static const String _baselineKey = 'telegram_alerts_baseline_done';

  static Future<bool> sendAlert(String title, String body) async {
    try {
      final active = await _storage.read(key: 'sms_active_is_active');
      final on = await _storage.read(key: 'sms_active_is_on');
      if (active != 'true' || on == 'false') return false;
      final token = await _storage.read(key: 'sms_active_bot_token');
      final chatId = await _storage.read(key: 'sms_active_chat_id');
      if (token == null || token.isEmpty || chatId == null || chatId.isEmpty) {
        return false;
      }
      final text = body.isEmpty ? title : '$title\n$body';
      final response = await http
          .post(
            Uri.parse('https://api.telegram.org/bot$token/sendMessage'),
            body: {'chat_id': chatId, 'text': 'CART3R Alert\n$text'},
          )
          .timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return response.statusCode == 200 && decoded['ok'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Sends app notifications that have not been sent to the user's bot
  /// yet. The first sync only records a baseline, so old notifications
  /// are never flooded to Telegram after activation.
  static Future<void> syncNotifications(List<AppNotification> items) async {
    try {
      final baseline = await _storage.read(key: _baselineKey);
      final sentRaw = await _storage.read(key: _sentIdsKey);
      final sent = <String>{
        if (sentRaw != null && sentRaw.isNotEmpty) ...sentRaw.split(','),
      };
      if (baseline != 'true') {
        sent.addAll(items.map((n) => n.id).where((id) => id.isNotEmpty));
        await _save(sent);
        await _storage.write(key: _baselineKey, value: 'true');
        return;
      }
      final fresh = items
          .where((n) => n.id.isNotEmpty && !sent.contains(n.id))
          .toList()
          .reversed;
      for (final n in fresh) {
        if (await sendAlert(n.title, n.body)) {
          sent.add(n.id);
        }
      }
      await _save(sent);
    } catch (_) {
      // Alerts are best-effort and must never break the inbox.
    }
  }

  static Future<void> _save(Set<String> sent) async {
    final trimmed = sent.toList();
    final keep = trimmed.length > 200
        ? trimmed.sublist(trimmed.length - 200)
        : trimmed;
    await _storage.write(key: _sentIdsKey, value: keep.join(','));
  }
}
