import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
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
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.balanceGradient,
                border: Border.all(color: AppColors.electricBlue, width: 2),
              ),
              child: Center(
                child: Text(
                  (user?.name.isNotEmpty ?? false)
                      ? user!.name.trim()[0].toUpperCase()
                      : 'C',
                  style: const TextStyle(
                      fontSize: 38, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(user?.name ?? '',
                style:
                    const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ),
          Center(
            child: Text('ID: ${user?.referralCode ?? ''}',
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
          Row(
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
          const SizedBox(height: 18),
          _MenuTile(
            icon: Icons.edit_outlined,
            title: lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'),
            onTap: () => showMessage(
                context,
                lang.t('প্রোফাইল সম্পাদনার সুযোগ শীঘ্রই সেটিংসে যোগ করা হবে।',
                    'Profile editing will be available in Settings soon.')),
          ),
          _MenuTile(
            icon: Icons.group_outlined,
            title: lang.t('রেফারেল প্রোগ্রাম', 'Referral Program'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const InviteScreen())),
          ),
          _MenuTile(
            icon: Icons.account_balance_wallet_outlined,
            title: lang.t('আমার আয় ও ওয়ালেট', 'My Earnings & Wallet'),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const WalletScreen(standalone: true))),
          ),
          _MenuTile(
            icon: Icons.card_giftcard_outlined,
            title: lang.t('ডেইলি বোনাস', 'Daily Bonus'),
            onTap: () => showMessage(
                context,
                lang.t('ডেইলি বোনাস হোম স্ক্রিন থেকে সংগ্রহ করা যাবে।',
                    'You can claim the daily bonus from the Home screen.')),
          ),
          _MenuTile(
            icon: Icons.help_outline,
            title: lang.t('সাহায্য ও সাপোর্ট', 'Help & Support'),
            onTap: () => showMessage(
                context,
                lang.t('সাহায্য পেতে সেটিংসের হেল্প সেন্টার দেখুন।',
                    'Please see the Help Center in Settings for support.')),
          ),
          _MenuTile(
            icon: Icons.info_outline,
            title: lang.t('CART3R সম্পর্কে', 'About CART3R'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: 'CART3R',
              applicationVersion: '1.0.0',
              children: const [
                Text('CART3R — Data Entry & Earning Platform'),
              ],
            ),
          ),
          _MenuTile(
            icon: Icons.settings_outlined,
            title: lang.t('সেটিংস', 'Settings'),
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
    );
  }
}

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
