import '../l10n/app_strings.dart';

/// Friendly relative time for feed posts / comments / messenger rows:
/// "এইমাত্র", "৫ মিনিট আগে", "৩ ঘণ্টা আগে", "২ দিন আগে", then a plain
/// date for anything older than a week. Bengali digits in Bengali mode.
String relativeTimeLabel(LanguageController lang, DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  final diff = DateTime.now().difference(local);
  String num(int n) => lang.isEnglish ? '$n' : _bnDigits(n);
  if (diff.isNegative || diff.inMinutes < 1) {
    return lang.t('এইমাত্র', 'Just now');
  }
  if (diff.inMinutes < 60) {
    return lang.t(
        '${num(diff.inMinutes)} মিনিট আগে', '${diff.inMinutes} min ago');
  }
  if (diff.inHours < 24) {
    return lang.t(
        '${num(diff.inHours)} ঘণ্টা আগে', '${diff.inHours} hours ago');
  }
  if (diff.inDays < 7) {
    return lang.t('${num(diff.inDays)} দিন আগে', '${diff.inDays} days ago');
  }
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  return lang.isEnglish
      ? '$d/$m/${local.year}'
      : '${_bnDigits(local.day)}/${_bnDigits(local.month)}/${_bnDigits(local.year)}';
}

String _bnDigits(int n) {
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return n.toString().split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : digits[i];
  }).join();
}
