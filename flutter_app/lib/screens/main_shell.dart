import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/referral_promo.dart';
import '../services/sponsored_break.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'tasks_screen.dart';
import 'wallet_screen.dart';

/// App shell with the premium bottom navigation from the design samples:
/// Home | Tasks | Wallet | Profile, the selected item sitting inside a
/// rounded blue→purple gradient pill.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Launch popups, once per app launch, after the session is restored
    // and the shell is on screen. Priority: the in-app UPDATE popup wins —
    // the referral promo is shown only when no update popup appeared.
    // The sponsored break comes last and only when NO popup showed on
    // this launch, so interruptions never stack.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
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

  static const _pages = [
    HomeScreen(),
    TasksScreen(),
    WalletScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final items = <(IconData, IconData, String)>[
      (Icons.home_outlined, Icons.home, lang.home),
      (Icons.assignment_outlined, Icons.assignment, lang.tasks),
      (Icons.account_balance_wallet_outlined, Icons.account_balance_wallet,
          lang.wallet),
      (Icons.person_outline, Icons.person, lang.profile),
    ];

    return GradientScaffold(
      body: IndexedStack(index: _index, children: _pages),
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
                for (var i = 0; i < items.length; i++)
                  Expanded(
                    child: _NavItem(
                      icon: items[i].$1,
                      activeIcon: items[i].$2,
                      label: items[i].$3,
                      selected: _index == i,
                      onTap: () => setState(() => _index = i),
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
