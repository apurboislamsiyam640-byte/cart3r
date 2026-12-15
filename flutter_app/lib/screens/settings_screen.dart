import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/sms_active_section.dart';
import '../admin/admin_panel_screen.dart';
import 'notifications_screen.dart';
import 'permission_manager_screen.dart';
import 'support_screen.dart';

/// Settings. The "Admin Panel" entry is rendered ONLY for the admin
/// account — normal users see no trace of it (owner's request after
/// spotting the tile on a regular user's phone). One tap opens the
/// panel for the admin; the server still enforces the admin role on
/// every admin API call as the real backstop.
///
/// The bottom "সাহায্য ও তথ্য" (Help & About) section shows the developer
/// credit and a WhatsApp contact row. The number comes from the server
/// setting `support_whatsapp` when available, with the owner's number as
/// the built-in fallback.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Fallback support number (owner's WhatsApp, international format).
  static const String _fallbackWhatsapp = '+8801943857640';

  String _supportWhatsapp = _fallbackWhatsapp;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await context.read<ApiService>().settings();
      if (mounted && settings.supportWhatsapp.trim().isNotEmpty) {
        setState(() => _supportWhatsapp = settings.supportWhatsapp.trim());
      }
    } catch (_) {
      // Offline / not configured: the fallback number stays.
    }
  }

  /// wa.me needs digits only, in international format.
  String get _whatsappDigits {
    var digits = _supportWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('01')) digits = '880$digits';
    return digits;
  }

  Future<void> _openWhatsapp() async {
    final uri = Uri.parse('https://wa.me/$_whatsappDigits');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      showMessage(
          context, 'WhatsApp খোলা যায়নি। নম্বরটি হলো $_supportWhatsapp',
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    return GradientScaffold(
      appBar: AppBar(title: Text(lang.settings)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (user != null)
              GlassCard(
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.purple.withOpacity(0.25),
                      child: Text(
                        user.name.isNotEmpty
                            ? user.name.trim()[0].toUpperCase()
                            : 'C',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(user.email,
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            const SmsActiveSection(),
            const SizedBox(height: 16),
            _tile(
              context,
              icon: Icons.language,
              title: lang.t('ভাষা', 'Language'),
              subtitle: lang.isEnglish ? 'English' : 'বাংলা',
              trailing: Switch(
                value: lang.isEnglish,
                onChanged: (v) => lang.setEnglish(v),
              ),
              onTap: lang.toggle,
            ),
            _tile(
              context,
              icon: Icons.notifications_outlined,
              title: lang.notifications,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const NotificationsScreen())),
            ),
            _tile(
              context,
              icon: Icons.support_agent_outlined,
              title: lang.t('সাপোর্ট', 'Support'),
              subtitle: lang.t('অ্যাপে মেসেজ পাঠান — Admin উত্তর দেবে',
                  'Message us in the app — the admin will reply'),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SupportScreen())),
            ),
            _tile(
              context,
              icon: Icons.security_outlined,
              title: lang.t('পারমিশন ম্যানেজার', 'Permission Manager'),
              subtitle: lang.t('কোন পারমিশন কেন লাগে — সহজ বাংলায়',
                  'Why each permission is needed, in plain words'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const PermissionManagerScreen())),
            ),
            _tile(
              context,
              icon: Icons.lock_outline,
              title: lang.t('পাসওয়ার্ড পরিবর্তন', 'Change Password'),
              onTap: () => _showChangePassword(context),
            ),
            // -------- Admin Panel entry (admin account only) --------
            // Hidden entirely from normal users. One-tap entry for the
            // owner: the server still enforces the admin role on every
            // admin API call, and the account login itself is the
            // protection.
            if (user?.isAdmin ?? false) ...[
              const SizedBox(height: 10),
              const Divider(color: Colors.white12),
              const SizedBox(height: 6),
              GlassCard(
                onTap: () {
                  auth.setAdminVerified(true);
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const AdminPanelScreen()));
                },
                child: Row(
                  children: [
                    Icon(Icons.admin_panel_settings,
                        color: AppColors.purpleBright, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Admin Panel',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800)),
                          Text(lang.t('শুধুমাত্র Admin-এর জন্য', 'Admins only'),
                              style:
                                  const TextStyle(color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                    StatusPill(
                        label: lang.t('লক করা', 'Locked'),
                        color: AppColors.orange),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _tile(
              context,
              icon: Icons.privacy_tip_outlined,
              title: lang.t('প্রাইভেসি পলিসি', 'Privacy Policy'),
              onTap: () => _showInfoPage(
                context,
                title: lang.t('প্রাইভেসি পলিসি', 'Privacy Policy'),
                body: lang.t(_privacyBn, _privacyEn),
              ),
            ),
            _tile(
              context,
              icon: Icons.description_outlined,
              title: lang.t('শর্তাবলী', 'Terms & Conditions'),
              onTap: () => _showInfoPage(
                context,
                title: lang.t('শর্তাবলী', 'Terms & Conditions'),
                body: lang.t(_termsBn, _termsEn),
              ),
            ),
            _tile(
              context,
              icon: Icons.system_update_outlined,
              title: lang.t('অ্যাপ আপডেট', 'App Update'),
              subtitle: lang.t('সংস্করণ 1.3.3', 'Version 1.3.3'),
              onTap: () => showMessage(
                  context,
                  lang.t('আপনি সর্বশেষ সংস্করণে আছেন (1.3.3)।',
                      'You are on the latest version (1.3.3).')),
            ),
            const SizedBox(height: 10),
            // -------- Help & About --------
            Text(lang.t('সাহায্য ও তথ্য', 'Help & About'),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            GlassCard(
              child: Column(
                children: [
                  const Cart3rBrand(subtitle: 'Data Entry & Earning'),
                  const SizedBox(height: 14),
                  const Divider(color: Colors.white12, height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconTile(
                        icon: Icons.code,
                        color: AppColors.electricBlue,
                        size: 42,
                        iconSize: 21,
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lang.t('ডেভেলপার', 'Developer'),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12)),
                          const Text('Developer: Siyam420',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 15)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: _openWhatsapp,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        color: AppColors.green.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: AppColors.green.withOpacity(0.45)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.chat,
                              color: AppColors.green, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    lang.t('WhatsApp-এ যোগাযোগ করুন',
                                        'Contact on WhatsApp'),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5)),
                                Text(_supportWhatsapp,
                                    style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 12.5)),
                              ],
                            ),
                          ),
                          const Icon(Icons.open_in_new,
                              color: AppColors.green, size: 17),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                await auth.logout();
                if (context.mounted) {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                }
              },
              icon: const Icon(Icons.logout, color: AppColors.danger),
              label: Text(lang.t('লগআউট', 'Log Out'),
                  style: const TextStyle(color: AppColors.danger)),
            ),
          ],
        ),
      ),
    );
  }

  void _showInfoPage(BuildContext context,
      {required String title, required String body}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GradientScaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: GlassCard(
                child: Text(body,
                    style: const TextStyle(height: 1.65, fontSize: 14.5)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Row(
          children: [
            Icon(icon, color: AppColors.electricBlue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title),
                  if (subtitle != null)
                    Text(subtitle,
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12.5)),
                ],
              ),
            ),
            trailing ??
                const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }

  void _showChangePassword(BuildContext context) {
    final current = TextEditingController();
    final next = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: const Text('পাসওয়ার্ড পরিবর্তন'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'বর্তমান পাসওয়ার্ড'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'নতুন পাসওয়ার্ড'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('বাতিল')),
          ElevatedButton(
            onPressed: () async {
              try {
                await context.read<AuthProvider>().api.changePassword(
                      currentPassword: current.text,
                      newPassword: next.text,
                    );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  showMessage(context, 'পাসওয়ার্ড পরিবর্তন হয়েছে।');
                }
              } catch (e) {
                if (ctx.mounted) {
                  showMessage(context, e.toString(), error: true);
                }
              }
            },
            child: const Text('সেভ করুন'),
          ),
        ],
      ),
    );
  }
}

const String _privacyBn =
    '''Data entry Homework আপনার নাম, Gmail ঠিকানা ও WhatsApp নম্বর শুধু অ্যাকাউন্ট তৈরি ও পরিচালনার জন্য ব্যবহার করে।

• আপনার ব্যালেন্স, টাস্ক ও উইথড্রর তথ্য আমাদের সার্ভারে নিরাপদে সংরক্ষিত থাকে।
• আমরা আপনার তথ্য কোনো তৃতীয় পক্ষের কাছে বিক্রি করি না।
• SMS Active সম্পর্কে সম্পূর্ণ তথ্য: আপনার SMS কোনো সার্ভারে পাঠানো হয় না, কোনো Admin-এর কাছেও পাঠানো হয় না। আপনার Bot Token, Chat ID ও বটের ইউজারনেম CART3R সার্ভারে বা Admin-এর কাছে যায় না — এগুলো শুধু আপনার ফোনের সুরক্ষিত স্টোরেজে থাকে। Verify চাপলে শুধু আপনার নিজের Telegram বটে একটি টেস্ট মেসেজ যায়। Settings থেকে Turn OFF করলে SMS Active বন্ধ থাকবে, আর Remove করলেই সেভ করা তথ্য ফোন থেকে মুছে যাবে।
• এই সংস্করণে অ্যাপ আপনার SMS পড়ে না বা ফরোয়ার্ড করে না, এবং লোকেশন ট্র্যাক করে না।
• অ্যাকাউন্ট চালানোর জন্য প্রয়োজনীয় তথ্য (নাম, Gmail, WhatsApp নম্বর, ব্যালেন্স, টাস্ক ও উইথড্রর রেকর্ড) ছাড়া অ্যাপ আপনার ব্যক্তিগত তথ্য নেয় না, এবং কোনো তথ্য তৃতীয় পক্ষের কাছে বিক্রি করে না।
• কোনো তথ্য মুছতে চাইলে WhatsApp-এ যোগাযোগ করুন।''';

const String _privacyEn =
    '''Data entry Homework uses your name, Gmail address and WhatsApp number only to create and manage your account.

• Your balance, task and withdrawal records are stored securely on our server.
• We never sell your information to third parties.
• SMS Active, in full: your SMS is not sent to any server and is not sent to any admin. Your Bot Token, Chat ID and bot username are not sent to the CART3R server or to any admin — they stay only in secure storage on your phone. Tapping Verify sends only a test message to your own Telegram bot. Turn OFF in Settings keeps SMS Active off, and tapping Remove deletes the saved information from your phone.
• This version of the app does not read or forward your SMS, and does not track your location.
• Apart from the information needed to run your account (name, Gmail, WhatsApp number, balance, task and withdrawal records), the app does not take your personal information, and it never sells any information to third parties.
• To request deletion of your data, contact us on WhatsApp.''';

const String _termsBn = '''Data entry Homework ব্যবহারের শর্তাবলী:

• প্রতিটি টাস্ক সততার সঙ্গে ও নির্দেশনা অনুযায়ী সম্পন্ন করতে হবে।
• জমা দেওয়া কাজ Admin যাচাই করার পরই ব্যালেন্সে টাকা যোগ হবে।
• ভুয়া তথ্য, একাধিক অ্যাকাউন্ট বা প্রতারণার চেষ্টা করলে অ্যাকাউন্ট স্থগিত করা হতে পারে।
• উইথড্রের জন্য ন্যূনতম ব্যালেন্স ও প্রয়োজনীয় রেফারেল শর্ত পূরণ করতে হবে।
• Admin যেকোনো সময় টাস্কের পুরস্কার ও নিয়ম পরিবর্তন করতে পারেন; পরিবর্তন নোটিফিকেশনে জানিয়ে দেওয়া হবে।''';

const String _termsEn = '''Terms of using Data entry Homework:

• Complete every task honestly and follow the task instructions.
• Money is added to your balance only after an admin verifies your submission.
• Fake information, multiple accounts or fraud attempts may lead to account suspension.
• Withdrawals require the minimum balance and the required referral conditions.
• Admins may change task rewards and rules at any time; changes are announced by notification.''';
