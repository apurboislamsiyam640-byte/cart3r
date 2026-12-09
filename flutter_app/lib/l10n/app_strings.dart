import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// BN/EN language holder for the whole app.
///
/// Bengali is the primary UI language; English is offered as an option in
/// Settings. Screens pick strings through [t] / the getters below, so the
/// switch applies everywhere it is used. The choice is persisted on the
/// device (flutter_secure_storage) and restored on the next launch.
class LanguageController extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  static const _key = 'cart3r_language_is_english';

  bool _isEnglish = false;
  bool get isEnglish => _isEnglish;

  LanguageController() {
    _restore();
  }

  Future<void> _restore() async {
    try {
      final saved = await _storage.read(key: _key);
      if (saved == '1' && !_isEnglish) {
        _isEnglish = true;
        notifyListeners();
      }
    } catch (_) {
      // Storage unavailable: fall back to Bengali for this session.
    }
  }

  Future<void> _persist() async {
    try {
      await _storage.write(key: _key, value: _isEnglish ? '1' : '0');
    } catch (_) {
      // Non-fatal: the choice still applies for this session.
    }
  }

  void toggle() => setEnglish(!_isEnglish);

  void setEnglish(bool value) {
    if (_isEnglish == value) return;
    _isEnglish = value;
    notifyListeners();
    _persist();
  }

  /// Pick a string by current language.
  String t(String bn, String en) => _isEnglish ? en : bn;

  String get home => t('হোম', 'Home');
  String get tasks => t('টাস্ক', 'Tasks');
  String get wallet => t('ওয়ালেট', 'Wallet');
  String get profile => t('প্রোফাইল', 'Profile');
  String get settings => t('সেটিংস', 'Settings');
  String get notifications => t('নোটিফিকেশন', 'Notifications');
  String get availableTasks => t('উপলব্ধ টাস্ক', 'Available Tasks');
  String get comingSoon => t('শীঘ্রই আসছে', 'Coming Soon');
}
