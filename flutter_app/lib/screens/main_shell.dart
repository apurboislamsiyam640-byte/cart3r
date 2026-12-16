import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../dm/dm_chat_screen.dart';
import '../dm/dm_list_screen.dart';
import '../l10n/app_strings.dart';
import '../live/admin_live_screen.dart';
import '../live/demo_watch_screen.dart';
import '../live/group_call_screen.dart';
import '../live/incoming_call_screen.dart';
import '../live/live_api.dart';
import '../live/live_controller.dart';
import '../live/live_pill.dart';
import '../live/live_support_screen.dart';
import '../services/api_service.dart';
import '../services/dashboard_voice.dart';
import '../services/auth_provider.dart';
import '../services/notification_permission_prompt.dart';
import '../services/push_notifications.dart';
import '../services/referral_promo.dart';
import '../services/sponsored_break.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'feed_screen.dart';
import 'home_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'support_screen.dart';
import 'tasks_screen.dart';
import 'wallet_screen.dart';

/// App shell with the premium bottom navigation from the design samples:
/// Home | Tasks | Feed | Wallet | Profile, the selected item sitting
/// inside a rounded blue→purple gradient pill. The Feed tab exists only
/// while the owner keeps the community Feed switched on in the Admin
/// Panel (GET /settings feedEnabled); tabs are tracked by key so hiding
/// the Feed can never land the user on the wrong page.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  String _selected = 'home';

  /// Community Feed on/off from the server settings. Defaults to on
  /// (the server default) until the settings fetch answers.
  bool _feedEnabled = true;

  /// Live status (demo/group active, incoming call), polled ~6s while
  /// logged in. Drives the live banner and the incoming-call screen.
  LiveStatus? _liveStatus;
  Timer? _livePoll;

  /// Call id already surfaced, so a ringing call pushes the incoming
  /// screen once, not every poll. Cleared when it stops ringing.
  String? _handledCallId;

  bool _handlePushType(String type, Map<String, dynamic> data) {
    if (!mounted) return false;
    switch (type) {
      case 'direct_message':
        final conversationId = data['conversationId']?.toString();
        if (conversationId != null && conversationId.isNotEmpty) {
          Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => DmChatScreen(conversationId: conversationId)));
        } else {
          // No id in the payload (e.g. cold start): land on the inbox.
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const DmListScreen()));
        }
        return true;
      case 'feed':
        setState(() => _selected = _feedEnabled ? 'feed' : 'home');
        return true;
      case 'support':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const SupportScreen()));
        return true;
      case 'call':
        // The status poll surfaces the incoming-call screen right away.
        _pollLive();
        return true;
      case 'live_demo':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const DemoWatchScreen()));
        return true;
      case 'group_call':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const GroupCallScreen()));
        return true;
      case 'live_support':
        final isAdmin = context.read<AuthProvider>().user?.isAdmin ?? false;
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                isAdmin ? const AdminLiveScreen() : const LiveSupportScreen()));
        return true;
      default:
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationsScreen()));
        return true;
    }
  }

  @override
  void dispose() {
    _livePoll?.cancel();
    if (PushNotifications.instance.navigationHandler == _handlePushType) {
      PushNotifications.instance.navigationHandler = null;
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    PushNotifications.instance.navigationHandler = _handlePushType;
    _loadFeedEnabled();
    _pollLive();
    // Dashboard greeting voice, once per app open, non-blocking.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().user;
      if (user != null) {
        DashboardVoice.instance
            .greet(name: user.name, createdAt: user.createdAt);
      }
    });
    _livePoll = Timer.periodic(const Duration(seconds: 6), (_) => _pollLive());
    // Launch popups, once per app launch, after the session is restored
    // and the shell is on screen. Order: UPDATE popup first (it keeps
    // priority — if it showed, everything else is skipped this launch),
    // then the notification-permission prompt, then the referral promo,
    // then the sponsored break. Each step runs only when NO earlier
    // popup showed, so interruptions never stack.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // If the app was opened from a push before this shell existed,
      // land on the pushed section first.
      final pendingPush = PushNotifications.instance.consumePending();
      if (pendingPush != null) {
        _handlePushType(pendingPush.type, pendingPush.data);
      }
      if (!mounted) return;
      // Each step already fails open on its own; the extra guards here
      // make sure an unexpected throw in one popup can never silently
      // swallow the rest of the chain (or surface as an unhandled error).
      var updateShown = false;
      try {
        updateShown = await UpdateService.maybeShowUpdateDialog(context);
      } catch (_) {
        // Broken update check: continue with the remaining popups.
      }
      if (!mounted || updateShown) return;
      var notificationShown = false;
      try {
        notificationShown =
            await NotificationPermissionPrompt.maybeShow(context);
      } catch (_) {
        // Broken permission prompt: continue with the remaining popups.
      }
      if (!mounted || notificationShown) return;
      var promoShown = false;
      try {
        promoShown = await ReferralPromo.maybeShow(context);
      } catch (_) {
        // Broken promo: continue to the sponsored break.
      }
      if (!mounted || promoShown) return;
      try {
        await SponsoredBreak.maybeShow(context, trigger: 'app_open');
      } catch (_) {
        // The sponsored break is optional decoration — never block entry.
      }
    });
  }

  Future<void> _loadFeedEnabled() async {
    try {
      final settings = await context.read<ApiService>().settings();
      if (mounted && settings.feedEnabled != _feedEnabled) {
        setState(() {
          _feedEnabled = settings.feedEnabled;
          if (!_feedEnabled && _selected == 'feed') _selected = 'home';
        });
      }
    } catch (_) {
      // Settings unreachable: keep the Feed tab (server default is on);
      // the feed screen itself surfaces any real error.
    }
  }

  /// Poll GET /live/status: demo/group banner state + incoming calls.
  /// Failures are silent (live may not be configured yet — 503 — and
  /// the shell must never break over it).
  Future<void> _pollLive() async {
    try {
      final status = await LiveApi(context.read<ApiService>()).status();
      if (!mounted) return;
      setState(() => _liveStatus = status);
      final incoming = status.incomingCall;
      if (incoming == null) {
        _handledCallId = null;
        return;
      }
      final controller = LiveController.instance;
      final alreadyInCall = controller.isActive &&
          controller.kind == LiveKind.call &&
          controller.sessionId == incoming.id;
      if (!alreadyInCall && _handledCallId != incoming.id) {
        _handledCallId = incoming.id;
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => IncomingCallScreen(call: incoming)),
        );
      }
    } catch (_) {
      // Live not configured / offline: no banner, no incoming screen.
    }
  }

  /// Slim banner when a Live Demo / Group Call is running and this
  /// phone is not already in it. Tap joins.
  Widget _liveBanner(LanguageController lang) {
    final status = _liveStatus;
    if (status == null) return const SizedBox.shrink();
    final controller = LiveController.instance;
    final inDemo = controller.isActive &&
        (controller.kind == LiveKind.demoWatch ||
            controller.kind == LiveKind.demoAdmin);
    final inGroup = controller.isActive &&
        (controller.kind == LiveKind.groupUser ||
            controller.kind == LiveKind.groupAdmin);
    final showDemo = status.demoActive && !inDemo;
    final showGroup = status.groupActive && !inGroup;
    if (!showDemo && !showGroup) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                showDemo ? const DemoWatchScreen() : const GroupCallScreen(),
          ),
        ),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: AppColors.navyCard.withOpacity(0.96),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: AppColors.green.withOpacity(0.55)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.45),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.green,
                ),
              ),
              const SizedBox(width: 9),
              Text(
                showDemo
                    ? lang.t(
                        'Live Demo চলছে — দেখুন', 'Live Demo is on — watch')
                    : lang.t('Group Call চলছে — যুক্ত হোন',
                        'Group Call is on — join'),
                style: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, size: 18, color: AppColors.green),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final tabs = <(String, IconData, IconData, String, Widget)>[
      ('home', Icons.home_outlined, Icons.home, lang.home, const HomeScreen()),
      (
        'tasks',
        Icons.assignment_outlined,
        Icons.assignment,
        lang.tasks,
        const TasksScreen()
      ),
      if (_feedEnabled)
        (
          'feed',
          Icons.dynamic_feed_outlined,
          Icons.dynamic_feed,
          lang.feed,
          const FeedScreen()
        ),
      (
        'wallet',
        Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet,
        lang.wallet,
        const WalletScreen()
      ),
      (
        'profile',
        Icons.person_outline,
        Icons.person,
        lang.profile,
        const ProfileScreen()
      ),
    ];
    final selectedIndex = tabs.indexWhere((t) => t.$1 == _selected);
    final index = selectedIndex < 0 ? 0 : selectedIndex;

    return GradientScaffold(
      body: Stack(
        children: [
          IndexedStack(index: index, children: [for (final t in tabs) t.$5]),
          // Live banner + session pill float above the tab content,
          // just over the bottom navigation.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedBuilder(
              animation: LiveController.instance,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _liveBanner(lang),
                  const LivePill(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.navBackground.withOpacity(0.96),
          border:
              Border(top: BorderSide(color: Colors.white.withOpacity(0.10))),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.45),
              blurRadius: 18,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                for (final tab in tabs)
                  Expanded(
                    child: _NavItem(
                      icon: tab.$2,
                      activeIcon: tab.$3,
                      label: tab.$4,
                      selected: _selected == tab.$1,
                      onTap: () => setState(() => _selected = tab.$1),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 7),
        decoration: BoxDecoration(
          gradient: selected ? AppColors.primaryGradient : null,
          borderRadius: BorderRadius.circular(16),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: AppColors.purple.withOpacity(0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(selected ? activeIcon : icon,
                size: 23, color: selected ? Colors.white : AppColors.textMuted),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
