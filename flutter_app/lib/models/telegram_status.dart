/// State of the Telegram channel-join gate for the logged-in user, as
/// reported by GET /telegram/status. The server is the source of truth:
/// [linked] means the user started the bot with their personal deep-link
/// code; [joined] means the server verified channel membership.
class TelegramStatus {
  final bool linked;
  final bool joined;
  final String channelUrl;
  final String botUsername;

  /// Deep link that opens the bot with the user's personal start code.
  /// Null once the account is linked (no code is issued anymore).
  final String? botStartUrl;

  const TelegramStatus({
    required this.linked,
    required this.joined,
    required this.channelUrl,
    required this.botUsername,
    this.botStartUrl,
  });

  factory TelegramStatus.fromJson(Map<String, dynamic> json) {
    final start = json['botStartUrl']?.toString();
    return TelegramStatus(
      linked: json['linked'] == true,
      joined: json['joined'] == true,
      channelUrl: json['channelUrl']?.toString() ??
          'https://t.me/dataentrywork640',
      botUsername: json['botUsername']?.toString() ?? '',
      botStartUrl: (start == null || start.isEmpty) ? null : start,
    );
  }
}
