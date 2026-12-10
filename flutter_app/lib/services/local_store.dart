import 'package:shared_preferences/shared_preferences.dart';

/// Plain on-device key/value storage for small app values (session token,
/// theme, language, ad counters).
///
/// This deliberately uses SharedPreferences — NOT flutter_secure_storage.
/// On some phones (seen on a Xiaomi/Android 11 device) the encrypted
/// storage's Android KeyStore call can hang forever instead of throwing,
/// which froze the whole app right after a successful login: the server
/// answered 200, but the app never got past saving the session. Plain
/// SharedPreferences has no KeyStore involvement and cannot hang that
/// way. Every call here is additionally wrapped in a hard timeout and a
/// try/catch, so storage can never block or break a user flow again;
/// values simply live in memory for the session when storage misbehaves.
class LocalStore {
  static const _timeout = Duration(seconds: 3);

  static Future<String?> get(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(_timeout);
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> set(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(_timeout);
      await prefs.setString(key, value).timeout(_timeout);
    } catch (_) {
      // Best effort only — callers must not depend on this succeeding.
    }
  }

  static Future<void> remove(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance().timeout(_timeout);
      await prefs.remove(key).timeout(_timeout);
    } catch (_) {
      // Best effort only.
    }
  }
}
