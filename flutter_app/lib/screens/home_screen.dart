import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/app_strings.dart';
import '../models/ads_config.dart';
import '../models/app_notification.dart';
import '../models/banner_item.dart';
import '../models/link_card.dart';
import '../models/home_layout.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/shimmer_cards.dart';
import '../widgets/banner_carousel.dart';
import '../widgets/coming_soon_card.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import '../dm/dm_list_screen.dart';
import 'browser_screen.dart';
import 'invite_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';
import 'task_details_screen.dart';
import 'tasks_screen.dart';
import 'withdraw_screen.dart';

/// Home dashboard, laid out after the approved design sample:
/// brand header, greeting, gradient balance card, Welcome Bonus card,
/// Quick Actions, More Tasks (Coming Soon rows), today's progress and
/// the Invite banner. Every amount shown comes from the server.
///
/// The sections below the header are ordered (and shown/hidden) by the
/// owner's Admin Panel layout (AppSettings.homeLayout, stored server-side);
/// when no layout arrives, Home renders in the factory order with every
/// section visible — exactly as it always has.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Wallet? _wallet;
  AppSettings _settings = const AppSettings();
  List<AppTask> _tasks = const [];
  List<BannerItem> _banners = const [];
  List<LinkCard> _linkCards = const [];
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
      // Parallel fetch: wallet/settings/tasks/banners/link-cards at once
      // instead of one-by-one, so Home appears in one round-trip time.
      final results = await Future.wait<dynamic>([
        api.wallet(),
        api.settings().catchError((_) => _settings),
        api.tasks().catchError((_) => const <AppTask>[]),
        api.banners().catchError((_) => const <BannerItem>[]),
        api.linkCards().catchError((_) => const <LinkCard>[]),
      ]);
      final wallet = results[0] as Wallet;
      _settings = results[1] as AppSettings;
      final tasks = results[2] as List<AppTask>;
      final banners = results[3] as List<BannerItem>;
      final linkCards = results[4] as List<LinkCard>;
      if (mounted) {
        setState(() {
          _wallet = wallet;
          _tasks = tasks;
          _banners = banners;
          _linkCards = linkCards;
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
    } catch (_) {
      // Non-API failure (e.g. a malformed payload failing to parse):
      // the spinner must still exit, landing on the retryable error view.
      if (mounted) {
        setState(() {
          _error = context.read<LanguageController>().t(
              'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
              'Something went wrong. Please try again.');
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

  String _greeting(LanguageController lang) {
    final hour = DateTime.now().hour;
    if (hour < 12) return lang.t('শুভ সকাল', 'Good Morning');
    if (hour < 17) return lang.t('শুভ দুপুর', 'Good Afternoon');
    return lang.t('শুভ সন্ধ্যা', 'Good Evening');
  }

  /// The 'header' section: brand row (logo, bell, avatar) + greeting.
  Widget _buildHeader(
      LanguageController lang, AppUser? user, String firstName) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ---- Brand header: logo left, bell + avatar right ----
        Row(
          children: [
            const Expanded(child: Cart3rBrand()),
            Stack(
              clipBehavior: Clip.none,
              children: [
                _CircleIconButton(
                  icon: Icons.notifications_outlined,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const NotificationsScreen())),
                ),
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.danger,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            InkWell(
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen())),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.primaryGradient,
                  border: Border.all(
                      color: Colors.white.withOpacity(0.35), width: 1.2),
                ),
                alignment: Alignment.center,
                child: Text(
                  firstName.isNotEmpty ? firstName[0].toUpperCase() : 'C',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // ---- Greeting ----
        Text('${_greeting(lang)} 👋',
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
        const SizedBox(height: 4),
        Text(
          lang.t('স্বাগতম, ${user?.name ?? ''}',
              'Welcome back, ${user?.name ?? ''}'),
          style: const TextStyle(
              fontSize: 22, fontWeight: FontWeight.w900, height: 1.25),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Text(lang.t('আজই আয় শুরু করুন!', "Let's earn today!"),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13.5)),
        const SizedBox(height: 18),
      ],
    );
  }

  /// Every Home section keyed by its layout id (see models/home_layout.dart).
  /// Spacing that used to sit between sections is folded into each section
  /// (as leading/trailing gaps) so any order still looks right.
  Map<String, Widget> _sectionWidgets({
    required LanguageController lang,
    required AppUser? user,
    required String firstName,
    required double welcomeBonus,
    required double progress,
    required int doneToday,
    required int totalToday,
  }) {
    return {
      'header': _buildHeader(lang, user, firstName),
      // ---- Admin notice (Admin Panel থেকে বদলানো যায়; খালি = লুকানো) ----
      'notice': _settings.appNoticeText.isEmpty
          ? const SizedBox.shrink()
          : Column(
              children: [
                GlassCard(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.campaign, color: AppColors.electricBlue),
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
            ),
      // ---- Banners: the admin's sliding carousel wins when it has items;
      // otherwise the static settings banner text (খালি থাকলে দেখাবে না).
      'banner': _banners.isNotEmpty
          ? Column(
              children: [
                BannerCarousel(banners: _banners),
                const SizedBox(height: 14),
              ],
            )
          : _settings.homeBannerText.isEmpty
              ? const SizedBox.shrink()
              : Column(
                  children: [
                    GlassCard(
                      gradient: AppColors.balanceGradient,
                      child: Row(
                        children: [
                          const Icon(Icons.celebration,
                              color: AppColors.gold, size: 30),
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
                ),
      // ---- Balance card (sample style) ----
      'balance': GlassCard(
        gradient: AppColors.balanceGradient,
        radius: 24,
        padding: const EdgeInsets.all(21),
        child: Stack(
          children: [
            Positioned(
              top: -6,
              right: -2,
              child: Icon(Icons.account_balance_wallet,
                  size: 74, color: Colors.white.withOpacity(0.14)),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.visibility_outlined,
                        size: 17, color: Colors.white70),
                    const SizedBox(width: 7),
                    Text(
                        lang.t('মোট ওয়ালেট ব্যালেন্স', 'Total Wallet Balance'),
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
                const SizedBox(height: 8),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: _wallet?.totalBalance ?? 0),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOut,
                  builder: (context, value, _) => Text(
                    formatTaka(value),
                    style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        height: 1.15),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _balanceStat(
                        lang.t('টাস্ক থেকে আয়', 'Task Earnings'),
                        formatTaka(_wallet?.taskEarnings ?? 0),
                      ),
                    ),
                    Container(
                        width: 1,
                        height: 34,
                        color: Colors.white.withOpacity(0.22)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _balanceStat(
                        lang.t('পেন্ডিং', 'Pending'),
                        formatTaka(_wallet?.pendingBalance ?? 0),
                      ),
                    ),
                    Container(
                        width: 1,
                        height: 34,
                        color: Colors.white.withOpacity(0.22)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _balanceStat(
                        lang.t('মোট তোলা', 'Withdrawn'),
                        formatTaka(_wallet?.totalWithdrawn ?? 0),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                          color: AppColors.green, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        lang.t(
                            'তোলার যোগ্য: ${formatTaka(_wallet?.availableBalance ?? 0)}',
                            'Available for withdrawal: ${formatTaka(_wallet?.availableBalance ?? 0)}'),
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12.5),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const WithdrawScreen())),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.20),
                          borderRadius: BorderRadius.circular(999),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.40)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(lang.t('উইথড্র', 'Withdraw'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13)),
                            const SizedBox(width: 5),
                            const Icon(Icons.arrow_forward, size: 15),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
      // ---- Welcome Bonus card (green glass, like the sample) ----
      'welcome_bonus': welcomeBonus <= 0
          ? const SizedBox.shrink()
          : Column(
              children: [
                const SizedBox(height: 12),
                GlassCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  borderColor: AppColors.green.withOpacity(0.45),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.green.withOpacity(0.18),
                          border: Border.all(
                              color: AppColors.green.withOpacity(0.7)),
                        ),
                        child: const Icon(Icons.check,
                            color: AppColors.green, size: 21),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(lang.t('ওয়েলকাম বোনাস', 'Welcome Bonus'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              lang.t('${formatTaka(welcomeBonus)} পেয়েছেন',
                                  '${formatTaka(welcomeBonus)} received'),
                              style: const TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.card_giftcard,
                          color: AppColors.purpleBright, size: 30),
                    ],
                  ),
                ),
              ],
            ),
      // ---- Quick Actions: neat 2x2 grid ----
      'quick_actions': Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 22),
          SectionHeader(
            title: lang.t('কুইক অ্যাকশন', 'Quick Actions'),
            subtitle: lang.t(
                'সবচেয়ে দরকারি কাজগুলো এক জায়গায়', 'Your most-used actions'),
            actionLabel: lang.t('সব টাস্ক', 'All Tasks'),
            onAction: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const TasksScreen(standalone: true))),
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.55,
            children: [
              _quickTile(
                icon: Icons.edit_note,
                color: AppColors.electricBlue,
                title: lang.t('ডাটা এন্ট্রি টাস্ক', 'Data Entry Tasks'),
                subtitle: lang.t('টাস্ক করে আয় করুন', 'Earn per task'),
                gradient: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const TasksScreen(standalone: true))),
              ),
              _quickTile(
                icon: Icons.card_giftcard,
                color: AppColors.purpleBright,
                title: lang.t('ডেইলি বোনাস', 'Daily Bonus'),
                subtitle: _claimingBonus
                    ? lang.t('অপেক্ষা করুন…', 'Please wait…')
                    : lang.t('প্রতিদিনের পুরস্কার নিন', 'Claim daily reward'),
                onTap: _claimingBonus ? null : _claimDailyBonus,
              ),
              _quickTile(
                icon: Icons.chat_bubble_outline,
                color: AppColors.cyan,
                title: lang.t('মেসেঞ্জার', 'Messenger'),
                subtitle: lang.t('বন্ধু, চ্যাট ও কল', 'Friends, chats & calls'),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DmListScreen())),
              ),
              _quickTile(
                icon: Icons.support_agent_outlined,
                color: AppColors.green,
                title: lang.t('সাপোর্ট সেন্টার', 'Support Center'),
                subtitle:
                    lang.t('সমস্যা হলে মেসেজ করুন', 'Message us for help'),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SupportScreen())),
              ),
            ],
          ),
          const SizedBox(height: 22),
        ],
      ),
      // ---- Owner link cards (Admin Panel → লিংক কার্ড); empty = hidden.
      'link_cards': _linkCardsSection(lang),
      // ---- Active tasks preview, then Coming Soon categories ----
      'more_tasks': Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: lang.t('সক্রিয় টাস্ক', 'Active Tasks'),
            subtitle: lang.t(
                'এখনই শুরু করা যায় এমন টাস্ক', 'Tasks you can start now'),
            actionLabel: lang.t('সব দেখুন', 'See All'),
            onAction: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const TasksScreen(standalone: true))),
          ),
          const SizedBox(height: 14),
          ..._activeTaskPreview(lang),
          const SizedBox(height: 6),
          SectionHeader(title: lang.t('আরও টাস্কের ধরন', 'More Task Types')),
          const SizedBox(height: 12),
          const ComingSoonRow(
            category: TaskCategory.survey,
            icon: Icons.fact_check,
            color: AppColors.green,
          ),
          const ComingSoonRow(
            category: TaskCategory.video,
            icon: Icons.play_circle_fill,
            color: AppColors.pink,
          ),
          const ComingSoonRow(
            category: TaskCategory.appInstall,
            icon: Icons.download,
            color: AppColors.orange,
          ),
          const ComingSoonRow(
            category: TaskCategory.imageTagging,
            icon: Icons.image,
            color: AppColors.cyan,
          ),
          const SizedBox(height: 10),
        ],
      ),
      // ---- Today's progress ----
      'progress': Column(
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(lang.t('আজকের অগ্রগতি', "Today's Progress"),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${(progress * 100).round()}%',
                        style: TextStyle(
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
                    valueColor: const AlwaysStoppedAnimation(AppColors.green),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                    lang.t('$doneToday / $totalToday টাস্ক সম্পন্ন',
                        '$doneToday / $totalToday tasks completed'),
                    style: const TextStyle(color: AppColors.textMuted)),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
      ),
      // ---- Invite banner (sample style, white pill button) ----
      'invite': GlassCard(
        gradient: AppColors.balanceGradient,
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const InviteScreen())),
        child: Row(
          children: [
            const Icon(Icons.group_add, size: 36, color: AppColors.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lang.t('বন্ধুদের ইনভাইট করুন', 'Invite Friends'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(
                    lang.t(
                        'প্রতি রেফারেলে ${formatTaka(_settings.referralBonus > 0 ? _settings.referralBonus : AppConfig.referralBonus)} বোনাস',
                        'Earn ${formatTaka(_settings.referralBonus > 0 ? _settings.referralBonus : AppConfig.referralBonus)} per referral'),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(lang.t('ইনভাইট করুন', 'Invite Now'),
                      style: const TextStyle(
                          color: Color(0xFF4C1D95),
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5)),
                  const SizedBox(width: 4),
                  const Icon(Icons.arrow_forward,
                      size: 14, color: Color(0xFF4C1D95)),
                ],
              ),
            ),
          ],
        ),
      ),
    };
  }

  Widget _balanceStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
        const SizedBox(height: 3),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900)),
      ],
    );
  }

  /// One quick-action grid tile.
  Widget _quickTile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
    bool gradient = false,
  }) {
    return GlassCard(
      gradient: gradient ? AppColors.balanceGradient : null,
      padding: const EdgeInsets.all(15),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: color, size: 46, iconSize: 24),
          const Spacer(),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 14.5, fontWeight: FontWeight.w800, height: 1.25)),
          const SizedBox(height: 3),
          Text(subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: gradient ? Colors.white70 : AppColors.textMuted,
                  fontSize: 12,
                  height: 1.3)),
        ],
      ),
    );
  }

  /// Up to three live, not-yet-done tasks (active/published first).
  List<Widget> _activeTaskPreview(LanguageController lang) {
    final active = AppTask.sortedActiveFirst(_tasks)
        .where((t) =>
            t.isPublished &&
            t.myStatus != 'submitted' &&
            t.myStatus != 'approved' &&
            t.myStatus != 'completed')
        .take(3)
        .toList();
    if (active.isEmpty) {
      return [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              Icon(Icons.assignment_outlined,
                  color: AppColors.electricBlue, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  lang.t(
                      'এখন কোনো সক্রিয় টাস্ক নেই। নতুন টাস্ক এলে নোটিফিকেশনে জানিয়ে দেওয়া হবে।',
                      'No active task right now. You will be notified when a new one arrives.'),
                  style:
                      const TextStyle(color: AppColors.textMuted, height: 1.45),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
      ];
    }
    return [
      for (final task in active)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => TaskDetailsScreen(task: task))),
            child: Row(
              children: [
                IconTile(
                    icon: Icons.description_outlined,
                    color: AppColors.electricBlue,
                    size: 46,
                    iconSize: 23),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              height: 1.3)),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                                color: AppColors.green, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            task.estimatedMinutes > 0
                                ? lang.t(
                                    'সক্রিয় • প্রায় ${task.estimatedMinutes} মিনিট',
                                    'Active • about ${task.estimatedMinutes} min')
                                : lang.t('সক্রিয়', 'Active'),
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(formatTaka(task.reward),
                        style: const TextStyle(
                            color: AppColors.gold,
                            fontSize: 15,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 2),
                    Text(lang.t('শুরু করুন ›', 'Start ›'),
                        style: TextStyle(
                            color: AppColors.electricBlue,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  /// Browser section card (Admin Panel → ব্রাউজার সেকশন), shown only
  /// when enabled with a URL. Opens the in-app WebView.
  Widget _browserCard(LanguageController lang) {
    final browser = _settings.browser;
    final host = Uri.tryParse(browser.url.trim())?.host ?? '';
    return GlassCard(
      gradient: AppColors.balanceGradient,
      padding: const EdgeInsets.all(17),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => BrowserScreen(
              url: browser.url.trim(), title: browser.displayTitle))),
      child: Row(
        children: [
          const IconTile(
              icon: Icons.language_outlined,
              color: AppColors.cyan,
              size: 50,
              iconSize: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(browser.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                  host.isEmpty
                      ? lang.t('অ্যাপের ভেতরেই ওয়েবসাইট দেখুন',
                          'Browse inside the app')
                      : host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.20),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.40)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(lang.t('খুলুন', 'Open'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13)),
                const SizedBox(width: 5),
                const Icon(Icons.arrow_forward, size: 15),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Sponsored offers section: the owner's Direct Links as clearly-labeled
  /// cards (Admin Panel → বিজ্ঞাপন (Ads)). Shown only when ads are enabled
  /// and at least one link is set.
  Widget _buildSponsoredSection(LanguageController lang) {
    final links = _settings.ads.directLinks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: lang.t('স্পনসরড অফার', 'Sponsored Offers')),
        const SizedBox(height: 10),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: links.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) => _SponsoredCard(link: links[i]),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Owner-added dashboard link cards. Each card: image on top, title,
  /// gradient Start button opening the link externally. No active cards
  /// = the section renders nothing at all.
  Widget _linkCardsSection(LanguageController lang) {
    if (_linkCards.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: lang.t('বিশেষ লিংক', 'Special Links')),
        const SizedBox(height: 12),
        for (final card in _linkCards) ...[
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (card.imageBytes != null)
                  ClipRRect(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(20)),
                    child: AspectRatio(
                      aspectRatio: 16 / 7,
                      child: Image.memory(card.imageBytes!, fit: BoxFit.cover),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(card.title,
                          style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              height: 1.3)),
                      const SizedBox(height: 12),
                      GradientButton(
                        label: lang.t('শুরু করুন', 'Start'),
                        icon: Icons.play_arrow,
                        onPressed: () => _openLinkCard(card),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _openLinkCard(LinkCard card) async {
    final uri = Uri.tryParse(card.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final user = context.watch<AuthProvider>().user;
    final doneToday = _tasks
        .where((t) => t.myStatus == 'approved' || t.myStatus == 'completed')
        .length;
    final totalToday = _tasks.length;
    final progress =
        totalToday == 0 ? 0.0 : (doneToday / totalToday).clamp(0.0, 1.0);
    final welcomeBonus = _wallet?.welcomeBonus ?? 0;
    final firstName = (user?.name ?? '').trim().split(' ').first;
    final sectionWidgets = (_loading || _error != null)
        ? const <String, Widget>{}
        : _sectionWidgets(
            lang: lang,
            user: user,
            firstName: firstName,
            welcomeBonus: welcomeBonus,
            progress: progress,
            doneToday: doneToday,
            totalToday: totalToday,
          );

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async { AdRefresh.bump(); await _load(); },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            if (_loading || _error != null) ...[
              // While loading (or on error) only the header is shown above
              // the spinner / retry state — as before. The arranged layout
              // applies once the content has loaded.
              _buildHeader(lang, user, firstName),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: ShimmerCards(),
                )
              else
                EmptyState(
                    icon: Icons.cloud_off, message: _error!, onRetry: _load),
            ] else ...[
              // Content sections in the owner's saved order; hidden ones
              // are skipped. resolve() falls back to the factory layout
              // when the server sent nothing usable. Each section fades /
              // slides in once, staggered by its position (the key keeps
              // the animation state across rebuilds and reorders).
              for (final (index, section)
                  in HomeLayout.resolve(_settings.homeLayout).indexed) ...[
                if (section.visible)
                  FadeSlideIn(
                    key: ValueKey('home-section-${section.id}'),
                    delay: Duration(milliseconds: 60 * index),
                    child: sectionWidgets[section.id]!,
                  ),
                // Dashboard middle banner (Admin Panel → Ads): sits
                // between sections, clearly labeled, collapses when no
                // code is set so the layout never shows a blank box.
                if (index ==
                        HomeLayout.resolve(_settings.homeLayout).length ~/ 2 &&
                    _settings.ads.shouldShow('home'))
                  AdBannerWidget(
                    code: _settings.ads.bannerFor('home'),
                    dailyLimit: _settings.ads.dailyLimit,
                    topSpacing: 4,
                    bottomSpacing: 16,
                  ),
              ],
              // ---- Browser section (Admin Panel → ব্রাউজার সেকশন) ----
              if (_settings.browser.isVisible) ...[
                const SizedBox(height: 18),
                _browserCard(lang),
              ],
              // ---- Sponsored offers (Direct Links, Admin Panel → Ads) ----
              // Clearly-labeled cards; tapping one is the user's own
              // choice and opens the link in the external browser.
              if (_settings.ads.enabled &&
                  _settings.ads.directLinks.isNotEmpty) ...[
                const SizedBox(height: 20),
                _buildSponsoredSection(lang),
              ],
              // ---- Dashboard bottom banner (Admin Panel → Ads) ----
              if (_settings.ads.shouldShow('home2'))
                AdBannerWidget(
                  code: _settings.ads.bannerFor('home2'),
                  dailyLimit: _settings.ads.dailyLimit,
                  topSpacing: 16,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One sponsored offer card (a Direct Link). The "বিজ্ঞাপন" tag makes the
/// advertising nature explicit BEFORE the tap; tapping opens the link in
/// the external browser — the user's voluntary choice.
class _SponsoredCard extends StatelessWidget {
  final AdDirectLink link;
  const _SponsoredCard({required this.link});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final title = link.title.trim().isNotEmpty
        ? link.title.trim()
        : lang.t('বিশেষ অফার', 'Special Offer');
    return SizedBox(
      width: 218,
      child: GlassCard(
        padding: const EdgeInsets.all(14),
        onTap: () {
          final uri = Uri.tryParse(link.url.trim());
          if (uri != null) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(
                  icon: Icons.campaign,
                  color: AppColors.orange,
                  size: 38,
                  iconSize: 20,
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withOpacity(0.22)),
                  ),
                  child: Text(lang.t('বিজ্ঞাপন', 'Ad'),
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.textMuted)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, height: 1.3),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(lang.t('দেখুন', 'View'),
                    style: TextStyle(
                        color: AppColors.electricBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(width: 4),
                Icon(Icons.open_in_new,
                    size: 13, color: AppColors.electricBlue),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _CircleIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.07),
          border: Border.all(color: Colors.white.withOpacity(0.16)),
        ),
        child: Icon(icon, size: 20),
      ),
    );
  }
}
