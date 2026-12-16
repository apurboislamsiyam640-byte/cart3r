import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/user_model.dart';
import '../profile/profile_api.dart';
import '../profile/profile_cover.dart';
import '../profile/public_profile_screen.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'edit_profile_screen.dart';
import 'invite_screen.dart';
import 'settings_screen.dart';
import 'wallet_screen.dart';

/// My Profile: cover + avatar header with bio/About (the same public
/// profile everyone else sees), View/Edit entry points, user summary
/// and shortcuts (referrals, earnings, daily bonus, help, about).
/// Settings (incl. the locked Admin Panel entry) lives in Settings.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// Fresh cover/bio/about from GET /users/:id/profile. The AppUser
  /// copy is the instant fallback until this lands (and if it fails).
  PublicProfile? _public;
  String? _fetchedForId;
  bool _fetching = false;

  @override
  void initState() {
    super.initState();
    final userId = context.read<AuthProvider>().user?.id;
    if (userId != null && userId.isNotEmpty) _load(userId);
  }

  Future<void> _load(String userId) async {
    if (_fetching) return;
    _fetching = true;
    _fetchedForId = userId;
    try {
      final page = await ProfileApi(context.read<ApiService>()).profile(userId);
      if (mounted) setState(() => _public = page.profile);
    } catch (_) {
      // Silent: header falls back to the AppUser fields; pull-to-refresh
      // or returning from Edit retries.
    } finally {
      _fetching = false;
    }
  }

  Future<void> _refresh() async {
    final userId = context.read<AuthProvider>().user?.id;
    if (userId == null || userId.isEmpty) return;
    await _load(userId);
  }

  Future<void> _openEdit() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (mounted) _refresh();
  }

  Future<void> _openPublic() async {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;
    await openPublicProfile(context,
        userId: user.id,
        initialName: user.name,
        initialUserNo: user.userNo,
        initialAvatarData: user.avatarData);
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final user = context.watch<AuthProvider>().user;
    // Session restored after this screen first built: fetch once the
    // user id is known.
    if (user != null &&
        user.id.isNotEmpty &&
        _fetchedForId != user.id &&
        !_fetching) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(user.id));
    }
    final coverData = _public?.coverData ?? user?.coverData;
    final bio = (_public?.bio ?? user?.bio ?? '').trim();
    final about = (_public?.about ?? user?.about ?? '').trim();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async { AdRefresh.bump(); await _refresh(); },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          children: [
            Center(
              child: Text(lang.t('আমার প্রোফাইল', 'My Profile'),
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: const Duration(milliseconds: 40),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  ProfileCover(
                    coverData: coverData,
                    height: 150,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  Positioned(
                    bottom: -48,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.balanceGradient,
                        border:
                            Border.all(color: AppColors.electricBlue, width: 2),
                      ),
                      child: ClipOval(child: _avatarChild(user)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 58),
            Center(
              child: Text(user?.name ?? '',
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            if (bio.isNotEmpty) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  bio,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 14, height: 1.45),
                ),
              ),
            ],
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
                      Clipboard.setData(ClipboardData(text: '${user.userNo}'));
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
            const SizedBox(height: 16),
            FadeSlideIn(
              delay: const Duration(milliseconds: 80),
              child: Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: user == null ? null : _openPublic,
                        icon: const Icon(Icons.visibility_outlined, size: 19),
                        label: Text(lang.t('প্রোফাইল দেখুন', 'View Profile'),
                            overflow: TextOverflow.ellipsis),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GradientButton(
                      label: lang.t('সম্পাদনা', 'Edit Profile'),
                      icon: Icons.edit_outlined,
                      onPressed: user == null ? null : _openEdit,
                    ),
                  ),
                ],
              ),
            ),
            if (about.isNotEmpty) ...[
              const SizedBox(height: 14),
              FadeSlideIn(
                delay: const Duration(milliseconds: 100),
                child: GlassCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconTile(
                              icon: Icons.info_outline,
                              color: AppColors.purpleBright,
                              size: 34,
                              iconSize: 18),
                          const SizedBox(width: 10),
                          Text(lang.t('সম্পর্কে', 'About'),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(about,
                          style: const TextStyle(fontSize: 14.5, height: 1.5)),
                    ],
                  ),
                ),
              ),
            ],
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
            FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: _MenuTile(
                  icon: Icons.edit_outlined,
                  title: lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'),
                  onTap: _openEdit,
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 190),
                child: _MenuTile(
                  icon: Icons.group_outlined,
                  title: lang.t('রেফারেল প্রোগ্রাম', 'Referral Program'),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const InviteScreen())),
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 240),
                child: _MenuTile(
                  icon: Icons.account_balance_wallet_outlined,
                  title: lang.t('আমার আয় ও ওয়ালেট', 'My Earnings & Wallet'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const WalletScreen(standalone: true))),
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 290),
                child: _MenuTile(
                  icon: Icons.card_giftcard_outlined,
                  title: lang.t('ডেইলি বোনাস', 'Daily Bonus'),
                  onTap: () => showMessage(
                      context,
                      lang.t('ডেইলি বোনাস হোম স্ক্রিন থেকে সংগ্রহ করা যাবে।',
                          'You can claim the daily bonus from the Home screen.')),
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 340),
                child: _MenuTile(
                  icon: Icons.help_outline,
                  title: lang.t('সাহায্য ও সাপোর্ট', 'Help & Support'),
                  onTap: () => showMessage(
                      context,
                      lang.t('সাহায্য পেতে সেটিংসের হেল্প সেন্টার দেখুন।',
                          'Please see the Help Center in Settings for support.')),
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 390),
                child: _MenuTile(
                  icon: Icons.info_outline,
                  title: lang.t('Data entry Homework সম্পর্কে',
                      'About Data entry Homework'),
                  onTap: () => showAboutDialog(
                    context: context,
                    applicationName: 'Data entry Homework',
                    applicationVersion: '1.0.0',
                    children: const [
                      Text(
                          'Data entry Homework — Data Entry & Earning Platform'),
                    ],
                  ),
                )),
            FadeSlideIn(
                delay: const Duration(milliseconds: 440),
                child: _MenuTile(
                  icon: Icons.settings_outlined,
                  title: lang.t('সেটিংস', 'Settings'),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SettingsScreen())),
                )),
            // Visible banner ad slot (Admin Panel → Ads) at the very bottom
            // of the profile. Renders nothing when ads are off/unset.
            const AdSlotBanner(slot: 'profile', topSpacing: 4),
          ],
        ),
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
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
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
