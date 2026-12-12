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
import '../widgets/activation_section.dart';
import '../widgets/banner_carousel.dart';
import '../widgets/coming_soon_card.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'invite_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';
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
      // Sliding banners (Admin Panel থেকে দেওয়া). Optional: on failure the
      // static settings banner below is used instead.
      List<BannerItem> banners = const [];
      try {
        banners = await api.banners();
      } catch (_) {}
      // Dashboard link cards the owner added (Admin Panel → লিংক কার্ড).
      // Optional: on failure the section simply renders nothing.
      List<LinkCard> linkCards = const [];
      try {
        linkCards = await api.linkCards();
      } catch (_) {}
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
  Widget _buildHeader(LanguageController lang, AppUser? user, String firstName) {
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
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const SettingsScreen())),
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
        const SizedBox(height: 3),
        Text(
          lang.t('স্বাগতম, ${user?.name ?? ''}', 'Welcome back, ${user?.name ?? ''}'),
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          overflow: TextOverflow.ellipsis,
        ),
        Text(lang.t('আজই আয় শুরু করুন!', "Let's earn today!"),
            style: const TextStyle(color: AppColors.textMuted)),
        const SizedBox(height: 16),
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
                      Icon(Icons.campaign,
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
        padding: const EdgeInsets.all(20),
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
                    Text(lang.t('মোট ওয়ালেট ব্যালেন্স', 'Total Wallet Balance'),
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
                        fontSize: 32, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(height: 12),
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
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const WithdrawScreen())),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.20),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                              color: Colors.white.withOpacity(0.40)),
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
      // ---- Quick Actions ----
      'quick_actions': Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 20),
          SectionHeader(
            title: lang.t('কুইক অ্যাকশন', 'Quick Actions'),
            actionLabel: lang.t('সব দেখুন', 'See All'),
            onAction: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const TasksScreen(standalone: true))),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: GlassCard(
                  gradient: AppColors.balanceGradient,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const TasksScreen(standalone: true))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(
                        icon: Icons.edit_note,
                        color: AppColors.electricBlue,
                        size: 50,
                        iconSize: 27,
                      ),
                      const SizedBox(height: 12),
                      Text(lang.t('ডাটা এন্ট্রি টাস্ক', 'Data Entry Tasks'),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              lang.t('টাস্ক করে আয় করুন', 'Earn per task'),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12),
                            ),
                          ),
                          const Icon(Icons.chevron_right,
                              size: 17, color: Colors.white70),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GlassCard(
                  onTap: _claimingBonus ? null : _claimDailyBonus,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(
                        icon: Icons.card_giftcard,
                        color: AppColors.purpleBright,
                        size: 50,
                        iconSize: 27,
                      ),
                      const SizedBox(height: 12),
                      Text(lang.t('ডেইলি বোনাস', 'Daily Bonus'),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(
                        lang.t('প্রতিদিনের পুরস্কার নিন', 'Claim daily reward'),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.orange.withOpacity(0.20),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                              color: AppColors.orange.withOpacity(0.6)),
                        ),
                        child: _claimingBonus
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: AppColors.orange))
                            : Text(lang.t('বোনাস নিন', 'Claim'),
                                style: const TextStyle(
                                    color: AppColors.orange,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Support Center right on the dashboard (owner's request):
          // users no longer have to hunt for it inside Settings.
          GlassCard(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SupportScreen())),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                IconTile(
                  icon: Icons.support_agent_outlined,
                  color: AppColors.cyan,
                  size: 42,
                  iconSize: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lang.t('সাপোর্ট সেন্টার', 'Support Center'),
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700)),
                      Text(
                        lang.t('সমস্যা হলে এখান থেকে আমাদের মেসেজ করুন',
                            'Message us here if you need help'),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right,
                    size: 18, color: AppColors.textMuted),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
      // ---- Owner link cards (Admin Panel → লিংক কার্ড); empty = hidden.
      'link_cards': _linkCardsSection(lang),
      // ---- More Tasks (Coming Soon rows, sample style) ----
      'more_tasks': Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: lang.t('আরও টাস্ক', 'More Tasks')),
          const SizedBox(height: 10),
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
          const SizedBox(height: 8),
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
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const InviteScreen())),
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
                      child:
                          Image.memory(card.imageBytes!, fit: BoxFit.cover),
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
    final doneToday =
        _tasks.where((t) => t.myStatus == 'approved' || t.myStatus == 'completed').length;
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
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            if (_loading || _error != null) ...[
              // While loading (or on error) only the header is shown above
              // the spinner / retry state — as before. The arranged layout
              // applies once the content has loaded.
              _buildHeader(lang, user, firstName),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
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
              for (final (index, section) in HomeLayout.resolve(
                      _settings.homeLayout)
                  .indexed)
                if (section.visible)
                  FadeSlideIn(
                    key: ValueKey('home-section-${section.id}'),
                    delay: Duration(milliseconds: 60 * index),
                    child: sectionWidgets[section.id]!,
                  ),
              // ---- Sponsored offers (Direct Links, Admin Panel → Ads) ----
              // Clearly-labeled cards; tapping one is the user's own
              // choice and opens the link in the external browser.
              if (_settings.ads.enabled &&
                  _settings.ads.directLinks.isNotEmpty) ...[
                const SizedBox(height: 6),
                _buildSponsoredSection(lang),
              ],
              // ---- Home banner ad (Admin Panel → Ads), very bottom ----
              if (_settings.ads.enabled &&
                  _settings.ads.bannerFor('home').trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                AdBannerWidget(code: _settings.ads.bannerFor('home')),
              ],
            ],
            const SizedBox(height: 14),
            const ActivationSection(),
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
