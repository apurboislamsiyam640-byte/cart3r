import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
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

  bool _handlePushType(String type) {
    if (!mounted) return false;
    switch (type) {
      case 'feed':
        setState(() => _selected = _feedEnabled ? 'feed' : 'home');
        return true;
      case 'support':
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SupportScreen()));
        return true;
      default:
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const NotificationsScreen()));
        return true;
    }
  }

  @override
  void dispose() {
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
    // Launch popups, once per app launch, after the session is restored
    // and the shell is on screen. Priority: the in-app UPDATE popup wins —
    // the referral promo is shown only when no update popup appeared.
    // The sponsored break comes last and only when NO popup showed on
    // this launch, so interruptions never stack.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // If the app was opened from a push before this shell existed,
      // land on the pushed section first.
      final pendingPush = PushNotifications.instance.consumePendingType();
      if (pendingPush != null) _handlePushType(pendingPush);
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

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final tabs = <(String, IconData, IconData, String, Widget)>[
      ('home', Icons.home_outlined, Icons.home, lang.home,
          const HomeScreen()),
      ('tasks', Icons.assignment_outlined, Icons.assignment, lang.tasks,
          const TasksScreen()),
      if (_feedEnabled)
        ('feed', Icons.dynamic_feed_outlined, Icons.dynamic_feed, lang.feed,
            const FeedScreen()),
      ('wallet', Icons.account_balance_wallet_outlined,
          Icons.account_balance_wallet, lang.wallet, const WalletScreen()),
      ('profile', Icons.person_outline, Icons.person, lang.profile,
          const ProfileScreen()),
    ];
    final selectedIndex = tabs.indexWhere((t) => t.$1 == _selected);
    final index = selectedIndex < 0 ? 0 : selectedIndex;

    return GradientScaffold(
      body: IndexedStack(
          index: index, children: [for (final t in tabs) t.$5]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.navBackground.withOpacity(0.96),
          border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.10))),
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
                size: 23,
                color: selected ? Colors.white : AppColors.textMuted),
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
