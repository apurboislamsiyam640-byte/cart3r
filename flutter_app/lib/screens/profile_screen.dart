import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/user_model.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'edit_profile_screen.dart';
import 'invite_screen.dart';
import 'settings_screen.dart';
import 'wallet_screen.dart';

/// My Profile: user summary + shortcuts (edit profile, referrals, earnings,
/// daily bonus, help, about). Settings (incl. the locked Admin Panel entry)
/// lives in the Settings screen.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final user = context.watch<AuthProvider>().user;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        children: [
          Center(
            child: Text(lang.t('আমার প্রোফাইল', 'My Profile'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 18),
          FadeSlideIn(
            delay: const Duration(milliseconds: 40),
            child: Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.balanceGradient,
                  border: Border.all(color: AppColors.electricBlue, width: 2),
                ),
                child: ClipOval(child: _avatarChild(user)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(user?.name ?? '',
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ),
          // Permanent User ID — server-assigned, never changes. Shown with a
          // copy button; it is NOT the referral code (shown separately).
          if (user?.userNo != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${lang.t('ইউজার আইডি', 'User ID')}: #${user!.userNo}',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.electricBlue),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 16),
                  color: AppColors.textMuted,
                  visualDensity: VisualDensity.compact,
                  tooltip: lang.t('কপি করুন', 'Copy'),
                  onPressed: () {
                    Clipboard.setData(
                        ClipboardData(text: '${user.userNo}'));
                    showMessage(context,
                        lang.t('ইউজার আইডি কপি হয়েছে', 'User ID copied'));
                  },
                ),
              ],
            ),
          Center(
            child: Text(
                '${lang.t('রেফারেল কোড', 'Referral Code')}: ${user?.referralCode ?? ''}',
                style: const TextStyle(color: AppColors.textMuted)),
          ),
          const SizedBox(height: 6),
          Center(
            child: StatusPill(
              // No OTP is collected, so accounts are never shown as verified.
              label: (user?.isSuspended ?? false)
                  ? lang.t('অ্যাকাউন্ট স্থগিত আছে', 'Account Suspended')
                  : lang.t('সক্রিয় অ্যাকাউন্ট', 'Active Account'),
              color: (user?.isSuspended ?? false)
                  ? AppColors.danger
                  : AppColors.green,
            ),
          ),
          const SizedBox(height: 18),
          FadeSlideIn(
            delay: const Duration(milliseconds: 100),
            child: Row(
              children: [
              Expanded(
                child: _StatBox(
                    value: '${user?.totalTasks ?? 0}',
                    label: lang.t('টাস্ক', 'Tasks')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatBox(
                    value: formatTaka(user?.totalEarnings ?? 0),
                    label: lang.t('মোট আয়', 'Earnings')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatBox(
                    value:
                        '${(user?.successRate ?? 0).toStringAsFixed(0)}%',
                    label: lang.t('সাফল্যের হার', 'Success Rate')),
              ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FadeSlideIn(delay: const Duration(milliseconds: 140), child: _MenuTile(
            icon: Icons.edit_outlined,
            title: lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const EditProfileScreen())),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 190), child: _MenuTile(
            icon: Icons.group_outlined,
            title: lang.t('রেফারেল প্রোগ্রাম', 'Referral Program'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const InviteScreen())),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 240), child: _MenuTile(
            icon: Icons.account_balance_wallet_outlined,
            title: lang.t('আমার আয় ও ওয়ালেট', 'My Earnings & Wallet'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const WalletScreen(standalone: true))),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 290), child: _MenuTile(
            icon: Icons.card_giftcard_outlined,
            title: lang.t('ডেইলি বোনাস', 'Daily Bonus'),
            onTap: () => showMessage(
                context,
                lang.t('ডেইলি বোনাস হোম স্ক্রিন থেকে সংগ্রহ করা যাবে।',
                    'You can claim the daily bonus from the Home screen.')),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 340), child: _MenuTile(
            icon: Icons.help_outline,
            title: lang.t('সাহায্য ও সাপোর্ট', 'Help & Support'),
            onTap: () => showMessage(
                context,
                lang.t('সাহায্য পেতে সেটিংসের হেল্প সেন্টার দেখুন।',
                    'Please see the Help Center in Settings for support.')),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 390), child: _MenuTile(
            icon: Icons.info_outline,
            title: lang.t('Data entry Homework সম্পর্কে', 'About Data entry Homework'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'Data entry Homework',
              applicationVersion: '1.0.0',
              children: const [
                Text('Data entry Homework — Data Entry & Earning Platform'),
              ],
            ),
          )),
          FadeSlideIn(delay: const Duration(milliseconds: 440), child: _MenuTile(
            icon: Icons.settings_outlined,
            title: lang.t('সেটিংস', 'Settings'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen())),
          )),
          // Visible banner ad slot (Admin Panel → Ads) at the very bottom
          // of the profile. Renders nothing when ads are off/unset.
          const AdSlotBanner(slot: 'profile', topSpacing: 4),
        ],
      ),
    );
  }
}

/// Avatar content for the profile header: the user's photo (base64 JPEG
/// from the server) when one is set, otherwise the name's initial letter.
Widget _avatarChild(AppUser? user) {
  if (user != null && user.hasAvatar) {
    try {
      return Image.memory(
        base64Decode(user.avatarData!),
        fit: BoxFit.cover,
        width: 96,
        height: 96,
        errorBuilder: (_, __, ___) => _initialLetter(user),
      );
    } catch (_) {
      // Corrupt base64 — fall through to the initial letter.
    }
  }
  return _initialLetter(user);
}

Widget _initialLetter(AppUser? user) => Center(
      child: Text(
        (user?.name.isNotEmpty ?? false)
            ? user!.name.trim()[0].toUpperCase()
            : 'C',
        style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w900),
      ),
    );

class _StatBox extends StatelessWidget {
  final String value;
  final String label;
  const _StatBox({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  const _MenuTile(
      {required this.icon, required this.title, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: AppColors.electricBlue),
            const SizedBox(width: 12),
            Expanded(child: Text(title)),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
