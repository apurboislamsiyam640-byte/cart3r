import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../admin/admin_gate_screen.dart';
import 'notifications_screen.dart';
import 'permission_manager_screen.dart';

/// Settings. Contains the locked "Admin Panel" entry: every user can see
/// the label, but opening it requires the server-side admin gate
/// (role == admin + admin password). Nothing is unlocked on the device.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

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
              icon: Icons.security_outlined,
              title: 'পারমিশন ম্যানেজার',
              subtitle: 'কোন পারমিশন কেন লাগে — বড় করে বাংলায়',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const PermissionManagerScreen())),
            ),
            _tile(
              context,
              icon: Icons.lock_outline,
              title: 'পাসওয়ার্ড পরিবর্তন',
              onTap: () => _showChangePassword(context),
            ),
            const SizedBox(height: 10),
            const Divider(color: Colors.white12),
            const SizedBox(height: 6),
            // -------- Locked Admin Panel entry --------
            GlassCard(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const AdminGateScreen())),
              child: const Row(
                children: [
                  Icon(Icons.admin_panel_settings,
                      color: AppColors.purpleBright, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Admin Panel',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        Text('শুধুমাত্র Admin-এর জন্য',
                            style: TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  StatusPill(label: '🔒 লক করা', color: AppColors.orange),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _tile(
              context,
              icon: Icons.privacy_tip_outlined,
              title: 'প্রাইভেসি পলিসি',
              onTap: () => showMessage(context,
                  'প্রাইভেসি পলিসি পেজটি সার্ভার থেকে লোড হবে (placeholder)।'),
            ),
            _tile(
              context,
              icon: Icons.description_outlined,
              title: 'শর্তাবলী (Terms & Conditions)',
              onTap: () => showMessage(context,
                  'শর্তাবলী পেজটি সার্ভার থেকে লোড হবে (placeholder)।'),
            ),
            _tile(
              context,
              icon: Icons.system_update_outlined,
              title: 'অ্যাপ আপডেট চেক',
              onTap: () =>
                  showMessage(context, 'আপনি সর্বশেষ সংস্করণে আছেন (1.0.0)।'),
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
              label: const Text('লগআউট',
                  style: TextStyle(color: AppColors.danger)),
            ),
          ],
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
              decoration: const InputDecoration(labelText: 'বর্তমান পাসওয়ার্ড'),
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
