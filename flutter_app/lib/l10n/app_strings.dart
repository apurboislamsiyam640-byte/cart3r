import 'package:flutter/foundation.dart';

/// Very small BN/EN language holder.
///
/// Bengali is the primary UI language (per the master plan). English is a
/// simple toggle placeholder: core navigation / header strings switch, the
/// rest of the copy is still Bengali until full localisation files are added.
class LanguageController extends ChangeNotifier {
  bool _isEnglish = false;
  bool get isEnglish => _isEnglish;

  void toggle() {
    _isEnglish = !_isEnglish;
    notifyListeners();
  }

  void setEnglish(bool value) {
    if (_isEnglish == value) return;
    _isEnglish = value;
    notifyListeners();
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
