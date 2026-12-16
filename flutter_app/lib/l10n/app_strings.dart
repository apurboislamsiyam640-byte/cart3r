import 'package:flutter/foundation.dart';
import '../services/local_store.dart';

/// BN/EN language holder for the whole app.
///
/// Screens pick strings through [t] / the getters below, so the switch
/// applies everywhere it is used.
///
/// Who decides the language:
/// * If the user has ever toggled the language in Settings themselves,
///   that explicit choice wins forever (persisted on the device).
/// * Otherwise the app follows the owner's Admin Panel choice, served as
///   `appLanguage` by GET /settings and applied on every settings fetch
///   via [applyFromServer] (same pattern as the theme).
/// * Before any settings fetch answers, the previous behaviour stands:
///   the saved choice if there is one, else Bengali.
class LanguageController extends ChangeNotifier {
  static const _key = 'cart3r_language_is_english';
  static const _explicitKey = 'cart3r_language_explicit';

  /// The live controller (created once in main.dart), so ApiService can
  /// apply the server language on every settings fetch without a
  /// BuildContext — same pattern as ThemeController.instance.
  static LanguageController? instance;

  bool _isEnglish = false;
  bool get isEnglish => _isEnglish;

  /// True once the user has chosen a language in Settings themselves.
  bool _explicit = false;
  bool get hasExplicitChoice => _explicit;

  /// Completes when the saved choice has been read back, so a settings
  /// fetch that answers first can never override an explicit choice.
  late final Future<void> _ready;

  LanguageController() {
    instance = this;
    _ready = _restore();
  }

  Future<void> _restore() async {
    try {
      final explicit = await LocalStore.get(_explicitKey);
      final saved = await LocalStore.get(_key);
      // A saved value from before v1.1.9 also counts as the user's own
      // choice: it was only ever written when they toggled in Settings.
      _explicit = explicit == '1' || saved != null;
      if (saved != null) {
        final english = saved == '1';
        if (english != _isEnglish) {
          _isEnglish = english;
          notifyListeners();
        }
      }
    } catch (_) {
      // Storage unavailable: fall back to Bengali for this session.
    }
  }

  Future<void> _persist() async {
    try {
      await LocalStore.set(_key, _isEnglish ? '1' : '0');
      await LocalStore.set(_explicitKey, '1');
    } catch (_) {
      // Non-fatal: the choice still applies for this session.
    }
  }

  /// User toggled the language in Settings: their choice wins forever.
  void toggle() => setEnglish(!_isEnglish);

  void setEnglish(bool value) {
    _explicit = true;
    if (_isEnglish == value) {
      _persist();
      return;
    }
    _isEnglish = value;
    notifyListeners();
    _persist();
  }

  /// Apply the owner's Admin Panel language ('en'/'bn') from GET
  /// /settings. Ignored once the user has chosen their own language.
  /// Never persisted as the user's choice, so later Admin changes keep
  /// applying to users who never chose.
  Future<void> applyFromServer(String? language) async {
    if (language != 'en' && language != 'bn') return;
    await _ready;
    if (_explicit) return;
    final english = language == 'en';
    if (english == _isEnglish) return;
    _isEnglish = english;
    notifyListeners();
  }

  /// Pick a string by current language.
  String t(String bn, String en) => _isEnglish ? en : bn;

  String get home => t('হোম', 'Home');
  String get tasks => t('টাস্ক', 'Tasks');
  String get feed => t('ফিড', 'Feed');
  String get messenger => t('মেসেঞ্জার', 'Messenger');
  String get wallet => t('ওয়ালেট', 'Wallet');
  String get profile => t('প্রোফাইল', 'Profile');
  String get settings => t('সেটিংস', 'Settings');
  String get notifications => t('নোটিফিকেশন', 'Notifications');
  String get availableTasks => t('উপলব্ধ টাস্ক', 'Available Tasks');
  String get comingSoon => t('শীঘ্রই আসছে', 'Coming Soon');
}
