import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../screens/invite_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'api_service.dart';

/// Referral promo popup, shown ONCE per app launch after login (when the
/// MainShell appears) to encourage users to invite friends.
///
/// Priority rule: the in-app UPDATE popup wins. MainShell awaits
/// UpdateService.maybeShowUpdateDialog first and only calls this when no
/// update popup was shown on this launch.
class ReferralPromo {
  ReferralPromo._();

  static bool _shownThisLaunch = false;

  /// Shows the promo popup unless it already ran this launch. Returns
  /// true when the popup was actually shown (MainShell uses this to keep
  /// launch popups from stacking). Silently does nothing when the context
  /// is gone; a failed settings fetch only means the bonus amount is
  /// omitted from the text.
  static Future<bool> maybeShow(BuildContext context) async {
    if (_shownThisLaunch) return false;
    _shownThisLaunch = true;

    var referralBonus = 0.0;
    try {
      final settings = await context.read<ApiService>().settings();
      referralBonus = settings.referralBonus;
    } catch (_) {
      // Offline / server error: still show the promo, without an amount.
    }
    if (!context.mounted) return false;

    final lang = context.read<LanguageController>();
    final bonusLine = referralBonus > 0
        ? lang.t(
            'প্রতিটি সফল রেফারে পাবেন ${formatTaka(referralBonus)} বোনাস!',
            'Earn a ${formatTaka(referralBonus)} bonus for every successful referral!')
        : lang.t(
            'বন্ধু অ্যাকাউন্ট খুললেই আপনার ওয়ালেটে রেফারেল বোনাস যোগ হবে।',
            'Your wallet earns a referral bonus whenever a friend joins.');

    final invite = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CrownCMark(size: 44),
            const SizedBox(height: 14),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.purple.withOpacity(0.45),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(Icons.card_giftcard,
                  color: Colors.white, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              lang.t('বন্ধুদের আমন্ত্রণ জানান, সবাই মিলে আয় করুন!',
                  'Invite your friends — earn together!'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              bonusLine,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 20),
            GradientButton(
              label: lang.t('এখনই Invite করুন', 'Invite Now'),
              icon: Icons.share,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(lang.t('পরে', 'Later')),
            ),
          ],
        ),
      ),
    );

    if (invite == true && context.mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const InviteScreen()),
      );
    }
    return true;
  }
}
