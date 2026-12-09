import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../models/app_notification.dart';
import '../models/task_model.dart';
import '../models/wallet_model.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/coming_soon_card.dart';
import '../widgets/common_widgets.dart';
import 'invite_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'tasks_screen.dart';
import 'wallet_screen.dart';
import 'withdraw_screen.dart';

/// Home dashboard (second reference screenshot):
/// greeting, animated balance card, task categories (only Data Entry live,
/// the rest animated Coming Soon), today's progress, invite banner,
/// Daily Bonus and a clear Welcome Bonus indicator.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Wallet? _wallet;
  AppSettings _settings = const AppSettings();
  List<AppTask> _tasks = const [];
  bool _loading = true;
  String? _error;
  bool _claimingBonus = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<ApiService>();
      final wallet = await api.wallet();
      // Admin-editable settings (banner / notice texts, amounts). Optional:
      // if this fetch fails, sensible defaults are used and Home still works.
      try {
        _settings = await api.settings();
      } catch (_) {}
      List<AppTask> tasks = const [];
      try {
        tasks = await api.tasks();
      } catch (_) {
        // Home still works without the task preview.
      }
      if (mounted) {
        setState(() {
          _wallet = wallet;
          _tasks = tasks;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _claimDailyBonus() async {
    setState(() => _claimingBonus = true);
    try {
      final result = await context.read<ApiService>().claimDailyBonus();
      if (mounted) {
        showMessage(context,
            result['message']?.toString() ?? 'আজকের ডেইলি বোনাস যোগ হয়েছে!');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _claimingBonus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final doneToday =
        _tasks.where((t) => t.myStatus == 'approved' || t.myStatus == 'completed').length;
    final totalToday = _tasks.length;
    final progress =
        totalToday == 0 ? 0.0 : (doneToday / totalToday).clamp(0.0, 1.0);
    final welcomeBonus = _wallet?.welcomeBonus ?? 0;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            Row(
              children: [
                const Cart3rLogo(size: 40, showWordmark: false),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('হ্যালো, ${user?.name ?? ''} 👋',
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700),
                          overflow: TextOverflow.ellipsis),
                      const Text('ফিরে আসায় স্বাগতম!',
                          style: TextStyle(color: AppColors.textMuted)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const NotificationsScreen())),
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SettingsScreen())),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              EmptyState(
                  icon: Icons.cloud_off,
                  message: _error!,
                  onRetry: _load)
            else ...[
              // ---- Admin notice (Admin Panel থেকে বদলানো যায়; খালি = লুকানো) ----
              if (_settings.appNoticeText.isNotEmpty) ...[
                GlassCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.campaign,
                          color: AppColors.electricBlue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_settings.appNoticeText,
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, height: 1.45)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              // ---- Admin home banner text (খালি থাকলে দেখাবে না) ----
              if (_settings.homeBannerText.isNotEmpty) ...[
                GlassCard(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1D4ED8), Color(0xFF7C3AED)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.celebration,
                          color: Color(0xFFFFC93C), size: 30),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(_settings.homeBannerText,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, height: 1.45)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              // ---- Balance card with the Welcome Bonus shown clearly ----
              GlassCard(
                gradient: AppColors.balanceGradient,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.account_balance_wallet, color: Colors.white70),
                        SizedBox(width: 8),
                        Text('আপনার ব্যালেন্স',
                            style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: _wallet?.availableBalance ?? 0),
                      duration: const Duration(milliseconds: 700),
                      builder: (context, value, _) => Text(
                        formatTaka(value),
                        style: const TextStyle(
                            fontSize: 32, fontWeight: FontWeight.w900),
                      ),
                    ),
                    if (welcomeBonus > 0) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(999),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.celebration,
                                size: 16, color: Color(0xFFFFC93C)),
                            const SizedBox(width: 6),
                            Text(
                              'ওয়েলকাম বোনাস ${formatTaka(welcomeBonus)} পেয়েছেন',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: 170,
                      child: GradientButton(
                        label: 'উইথড্র করুন',
                        icon: Icons.arrow_forward,
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const WithdrawScreen())),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // ---- Categories: Data Entry live, others Coming Soon ----
              const Text('টাস্কের ধরন',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.45,
                children: [
                  GlassCard(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const TasksScreen(standalone: true))),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.edit_note,
                            color: AppColors.electricBlue, size: 30),
                        SizedBox(height: 10),
                        Text('ডাটা এন্ট্রি টাস্ক',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        SizedBox(height: 4),
                        StatusPill(label: 'চালু আছে', color: AppColors.green),
                      ],
                    ),
                  ),
                  const ComingSoonCard(
                    category: TaskCategory.survey,
                    icon: Icons.fact_check,
                    color: AppColors.green,
                  ),
                  const ComingSoonCard(
                    category: TaskCategory.appInstall,
                    icon: Icons.download,
                    color: AppColors.orange,
                  ),
                  const ComingSoonCard(
                    category: TaskCategory.video,
                    icon: Icons.play_circle_fill,
                    color: AppColors.pink,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              // ---- Today's progress ----
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('আজকের অগ্রগতি',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text('${(progress * 100).round()}%',
                            style: const TextStyle(
                                color: AppColors.electricBlue,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 9,
                        backgroundColor: Colors.white.withOpacity(0.12),
                        valueColor:
                            const AlwaysStoppedAnimation(AppColors.green),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('$doneToday / $totalToday টাস্ক সম্পন্ন',
                        style: const TextStyle(color: AppColors.textMuted)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // ---- Daily bonus ----
              GlassCard(
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard,
                        color: AppColors.purpleBright, size: 34),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ডেইলি বোনাস',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          Text('প্রতিদিন লগইন করে বোনাস নিন',
                              style: TextStyle(color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: _claimingBonus ? null : _claimDailyBonus,
                      child: _claimingBonus
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('নিন'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // ---- Invite banner ----
              GlassCard(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4C1D95), Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const InviteScreen())),
                child: Row(
                  children: [
                    const Icon(Icons.redeem, size: 40, color: Color(0xFFFFC93C)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'বন্ধুদের ইনভাইট করুন\nপ্রতি রেফারেলে ${formatTaka(AppConfig.referralBonus)} বোনাস!',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const WalletScreen(standalone: true))),
                icon: const Icon(Icons.account_balance_wallet_outlined),
                label: const Text('আমার ওয়ালেট দেখুন'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
