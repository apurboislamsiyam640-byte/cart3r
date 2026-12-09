/// App-wide configuration.
///
/// Only non-secret, client-safe values live here.
/// NEVER put secrets in the app: no Telegram bot token, no admin password,
/// no API keys. Secrets belong on the server only — the app sends admin
/// settings (e.g. Telegram settings) TO the server, which stores them.
class AppConfig {
  AppConfig._();

  /// Backend REST API base URL.
  /// Change this to the deployed custom server (Node.js + PostgreSQL).
  /// For a local dev server from the Android emulator use http://10.0.2.2:3000
  static const String apiBaseUrl = String.fromEnvironment(
    'CART3R_API_BASE_URL',
    defaultValue: 'https://api.cart3r.example.com',
  );

  /// Public base used to build referral links, e.g.
  /// https://cart3r.app/register?ref=USER123
  static const String publicBaseUrl = 'https://cart3r.app';

  /// Business defaults — mirrors of the server-side AppSettings defaults.
  /// The server is the source of truth; these are only display fallbacks
  /// until settings are fetched from GET /settings.
  static const double defaultMinWithdraw = 200; // ৳200
  static const double welcomeBonus = 50; // ৳50, granted server-side once
  static const double referralBonus = 20; // ৳20 to the referral owner

  static const Duration requestTimeout = Duration(seconds: 20);
}
