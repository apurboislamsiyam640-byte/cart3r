import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'api_service.dart';
import 'push_notifications.dart';

/// Friendly notification-permission popup, shown ONCE per app launch
/// after login (when the MainShell appears) if notifications are not
/// allowed yet — explaining WHY before the system prompt, in the same
/// style as the referral promo.
///
/// Launch order (MainShell): update popup first (it keeps priority;
/// if it showed, this is skipped that launch), then this prompt, then
/// the referral promo, then the sponsored break. If this prompt shows,
/// the promo/break are skipped that launch so popups never stack.
///
/// On Android < 13 there is no runtime notification permission and
/// permission_handler reports granted, so no popup appears there.
class NotificationPermissionPrompt {
  NotificationPermissionPrompt._();

  static bool _checkedThisLaunch = false;

  /// Shows the prompt when permission is missing. Returns true when
  /// the dialog was actually shown (MainShell uses this to keep launch
  /// popups from stacking), false when already granted / already
  /// checked this launch / anything failed (fails open, silently).
  static Future<bool> maybeShow(BuildContext context) async {
    if (_checkedThisLaunch) return false;
    _checkedThisLaunch = true;

    final PermissionStatus status;
    try {
      status = await Permission.notification.status;
    } catch (_) {
      return false;
    }
    if (status.isGranted || status.isLimited) return false;
    if (!context.mounted) return false;

    final lang = context.read<LanguageController>();
    final api = context.read<ApiService>();

    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
              child: const Icon(Icons.notifications_active_outlined,
                  color: Colors.white, size: 32),
            ),
            const SizedBox(height: 16),
            Text(
              lang.t('নোটিফিকেশন চালু করুন', 'Turn on notifications'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              lang.t(
                'নতুন পোস্ট, নতুন টাস্ক, সাপোর্টের উত্তর, মেসেজ ও কল এলে সঙ্গে সঙ্গে জানতে পারবেন — অ্যাপ বন্ধ থাকলেও।',
                'Get notified right away about new posts, new tasks, support replies, messages and calls — even when the app is closed.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 20),
            GradientButton(
              label: lang.t('অনুমতি দিন', 'Allow'),
              icon: Icons.notifications_active_outlined,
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

    if (allow == true) {
      try {
        if (status.isPermanentlyDenied) {
          // The system prompt will not appear anymore; the only path
          // left is the app's system settings page.
          await openAppSettings();
        } else {
          final result = await Permission.notification.request();
          if (result.isGranted || result.isLimited) {
            // Permission just granted: make sure the FCM token is
            // fetched and registered for this user right away.
            await PushNotifications.instance.registerCurrentToken(api);
          }
        }
      } catch (_) {
        // Permission plumbing must never break app entry; the user can
        // still allow it later from Settings → Permission Manager.
      }
    }
    return true;
  }
}
