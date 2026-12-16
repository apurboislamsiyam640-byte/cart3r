import 'package:flutter/material.dart';
import '../models/json_num.dart';
import 'package:provider/provider.dart';

import '../live/admin_live_screen.dart';
import '../live/live_api.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'admin_ads_screen.dart';
import 'admin_browser_screen.dart';
import 'admin_banners_screen.dart';
import 'admin_dm_screen.dart';
import 'admin_feed_screen.dart';
import 'admin_home_layout_screen.dart';
import 'admin_referrals_screen.dart';
import 'admin_settings_edit_screen.dart';
import 'admin_submissions_screen.dart';
import 'admin_support_screen.dart';
import 'admin_tasks_screen.dart';
import 'admin_telegram_settings_screen.dart';
import 'admin_icon_screen.dart';
import 'admin_link_cards_screen.dart';
import 'admin_theme_screen.dart';
import 'admin_users_screen.dart';
import 'admin_withdrawals_screen.dart';

/// Admin dashboard hub. Reachable only after AdminGateScreen succeeds.
/// Shows server stats and links to user / withdrawal / task management,
/// announcement sending and Telegram settings.
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  Map<String, dynamic>? _stats;
  bool _loading = true;
  int _supportUnread = 0;
  int _liveWaiting = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<ApiService>();
    try {
      final stats = await api.adminStats();
      if (mounted) {
        setState(() {
          _stats = stats;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
    // Waiting live-support sessions get a badge on the Live tile.
    try {
      final sessions = await LiveApi(api).adminSupportSessions();
      if (mounted) {
        setState(
            () => _liveWaiting = sessions.where((s) => s.isWaiting).length);
      }
    } catch (_) {
      // Live not configured yet: badge stays hidden, panel still works.
    }
    // Unread support messages get a badge on the support tile, so the
    // owner can see new user messages the moment he opens the panel.
    // Source: the support-messenger all-users list (v1.1.9+); falls back
    // to the older conversations endpoint if that ever fails.
    try {
      final users = await api.adminSupportUsers();
      final unread = users.fold<int>(0, (sum, u) => sum + u.unreadCount);
      if (mounted) setState(() => _supportUnread = unread);
    } catch (_) {
      try {
        final conversations = await api.adminSupportConversations();
        final unread =
            conversations.fold<int>(0, (sum, c) => sum + c.unreadCount);
        if (mounted) setState(() => _supportUnread = unread);
      } catch (_) {
        // Badge is best-effort; the panel itself must never fail over it.
      }
    }
  }

  num _num(String key) => toDoubleOrNull(_stats?[key]) ?? 0;
  String _count(String key) => _num(key).round().toString();

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('Admin Panel')),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Row(
                children: [
                  Expanded(child: Cart3rBrand(subtitle: 'Admin Panel')),
                ],
              ),
              const SizedBox(height: 16),
              const Text('স্বাগতম, Admin 👋',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const Text('আজকের অবস্থা এক নজরে দেখুন।',
                  style: TextStyle(color: AppColors.textMuted)),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.35,
                  children: [
                    _StatTile('মোট ইউজার', _count('totalUsers'), Icons.group,
                        AppColors.electricBlue),
                    _StatTile('নতুন রেজিস্ট্রেশন', _count('newUsers'),
                        Icons.person_add, AppColors.purpleBright),
                    _StatTile(
                        'পেন্ডিং টাস্ক সাবমিশন',
                        _count('pendingSubmissions'),
                        Icons.pending_actions,
                        AppColors.orange),
                    _StatTile('পেন্ডিং উইথড্র', _count('pendingWithdrawals'),
                        Icons.payments, AppColors.pink),
                    _StatTile(
                        'মোট ওয়েলকাম বোনাস',
                        formatTaka(_num('totalWelcomeBonus')),
                        Icons.celebration,
                        AppColors.green),
                    _StatTile('মোট রেফারেল', _count('totalReferrals'),
                        Icons.share, AppColors.cyan),
                  ],
                ),
              const SizedBox(height: 18),
              _AdminTile(
                icon: Icons.group_outlined,
                title: 'ইউজার ম্যানেজমেন্ট',
                subtitle: 'তালিকা, বিবরণ, Ban / Restore',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminUsersScreen())),
              ),
              _AdminTile(
                icon: Icons.assignment_turned_in_outlined,
                title: 'টাস্ক সাবমিশন',
                subtitle: 'পেন্ডিং জমা সিরিয়াল অনুযায়ী — Approve / Reject',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminSubmissionsScreen())),
              ),
              _AdminTile(
                icon: Icons.people_alt_outlined,
                title: 'রেফারেল',
                subtitle: 'কে কয়টা রেফার করেছে + পেন্ডিং রিভিউ',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminReferralsScreen())),
              ),
              _AdminTile(
                icon: Icons.payments_outlined,
                title: 'উইথড্র রিকোয়েস্ট',
                subtitle: 'Pending → অনুমোদন (Paid) / বাতিল',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminWithdrawalsScreen())),
              ),
              _AdminTile(
                icon: Icons.add_task,
                title: 'টাস্ক নিয়ন্ত্রণ',
                subtitle: 'তালিকা, নতুন, এডিট, রিওয়ার্ড, চালু/বন্ধ, ডিলিট',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminTasksScreen())),
              ),
              _AdminTile(
                icon: Icons.campaign_outlined,
                title: 'ঘোষণা পাঠান',
                subtitle: 'সব ইউজারের নোটিফিকেশনে যাবে',
                onTap: () => _announcementDialog(context),
              ),
              _AdminTile(
                icon: Icons.support_agent_outlined,
                title: 'সাপোর্ট মেসেঞ্জার',
                badgeCount: _supportUnread,
                subtitle: _supportUnread > 0
                    ? '$_supportUnreadটি নতুন মেসেজ এসেছে — পড়ুন ও উত্তর দিন'
                    : 'সব ইউজারের লিস্ট — নতুন রেজিস্ট্রেশন নিজে থেকেই আসবে',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminSupportScreen())),
              ),
              _AdminTile(
                icon: Icons.live_tv_outlined,
                title: 'Live',
                badgeCount: _liveWaiting,
                subtitle: _liveWaiting > 0
                    ? '$_liveWaiting জন Support-এর জন্য অপেক্ষা করছেন — এখনই যুক্ত হোন'
                    : 'Live Support, Live Demo, Group Call — সব এক জায়গায়',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminLiveScreen())),
              ),
              _AdminTile(
                icon: Icons.dynamic_feed_outlined,
                title: 'ফিড মডারেশন',
                subtitle: 'ইউজারদের পোস্ট দেখুন, মুছুন, পোস্ট বন্ধ/চালু করুন',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminFeedScreen())),
              ),
              _AdminTile(
                icon: Icons.forum_outlined,
                title: 'Direct Messages',
                subtitle: 'ইউজারদের নিজেদের কথোপকথন দেখুন ও প্রয়োজনে মুছুন',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminDmScreen())),
              ),
              _AdminTile(
                icon: Icons.link_outlined,
                title: 'লিংক কার্ড',
                subtitle:
                    'ছবি + শিরোনাম + লিংক — সবার ড্যাশবোর্ডে Start বাটনসহ, অন/অফ করা যাবে',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminLinkCardsScreen())),
              ),
              _AdminTile(
                icon: Icons.tune_outlined,
                title: 'সব সেটিংস এডিট',
                subtitle: 'বোনাস, উইথড্র, রেফার নিয়ম, ব্যানার ও নোটিশের লেখা',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminSettingsEditScreen())),
              ),
              _AdminTile(
                icon: Icons.dashboard_customize_outlined,
                title: 'হোম স্ক্রিন সাজাও',
                subtitle: 'সেকশন টেনে সাজান ও দেখানো/লুকানো ঠিক করুন',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminHomeLayoutScreen())),
              ),
              _AdminTile(
                icon: Icons.view_carousel_outlined,
                title: 'ব্যানার নোটিশ',
                subtitle: 'স্লাইডিং ব্যানার যোগ/মুছুন, সময় সেট করুন',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminBannersScreen())),
              ),
              _AdminTile(
                icon: Icons.palette_outlined,
                title: 'ডিজাইন / থিম',
                subtitle:
                    '৭টি রেডিমেড ডিজাইন — সিলেক্ট করলেই সবার অ্যাপে বদলে যাবে',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminThemeScreen())),
              ),
              _AdminTile(
                icon: Icons.apps_outlined,
                title: 'অ্যাপ আইকন',
                subtitle: '২২টি আইকন — সিলেক্ট করলেই সবার ফোনে আইকন বদলে যাবে',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminIconScreen())),
              ),
              _AdminTile(
                icon: Icons.send_outlined,
                title: 'Telegram সেটিংস',
                subtitle: 'Bot Token + Chat ID — সার্ভারে সেভ হয়',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminTelegramSettingsScreen())),
              ),
              _AdminTile(
                icon: Icons.ads_click_outlined,
                title: 'বিজ্ঞাপন (Ads)',
                subtitle:
                    'Adsterra কোড/লিংক বসান — ব্যানার, স্পনসরড কার্ড ও বিরতি',
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminAdsScreen())),
              ),
              _AdminTile(
                icon: Icons.language_outlined,
                title: 'ব্রাউজার সেকশন',
                subtitle:
                    'হোমে ব্রাউজার কার্ড — নাম ও ওয়েবসাইটের লিংক বসান, অন/অফ করুন',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AdminBrowserScreen())),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _announcementDialog(BuildContext context) {
    final title = TextEditingController();
    final body = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: const Text('ঘোষণা পাঠান'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: title,
                decoration: const InputDecoration(labelText: 'শিরোনাম')),
            const SizedBox(height: 12),
            TextField(
                controller: body,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'বার্তা')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('বাতিল')),
          ElevatedButton(
            onPressed: () async {
              try {
                await context.read<ApiService>().adminSendAnnouncement(
                      title: title.text.trim(),
                      body: body.text.trim(),
                    );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  showMessage(context, 'ঘোষণা পাঠানো হয়েছে।');
                }
              } on ApiException catch (e) {
                if (ctx.mounted) showMessage(context, e.message, error: true);
              }
            },
            child: const Text('পাঠান'),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _StatTile(this.label, this.value, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconTile(icon: icon, color: color, size: 40, iconSize: 20),
          const SizedBox(height: 9),
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              overflow: TextOverflow.ellipsis),
          Text(label,
              style:
                  const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _AdminTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final int badgeCount;
  const _AdminTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: onTap,
        child: Row(
          children: [
            IconTile(
                icon: icon,
                color: AppColors.purpleBright,
                size: 40,
                iconSize: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      if (badgeCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('$badgeCount',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ],
                  ),
                  Text(subtitle,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
