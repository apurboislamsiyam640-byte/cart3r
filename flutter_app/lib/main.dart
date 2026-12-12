import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'l10n/app_strings.dart';
import 'live/live_controller.dart';
import 'screens/splash_screen.dart';
import 'screens/telegram_gate_screen.dart';
import 'services/api_service.dart';
import 'services/auth_provider.dart';
import 'services/push_notifications.dart';
import 'theme/app_theme.dart';
import 'activation_sectio.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Push is best-effort: initialize() swallows Firebase/Play Services
  // failures and is time-boxed inside, so startup/login never depend on it.
  await PushNotifications.instance.initialize();
  // Wake the free-tier backend (serverless cold start + database) while
  // the splash is on screen, so login / registration don't pay the full
  // wake-up delay. Fire-and-forget — errors are swallowed inside.
  ApiService().warmUp();
  runApp(const Cart3rApp());
}

class Cart3rApp extends StatelessWidget {
  const Cart3rApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiService>(create: (_) => ApiService()),
        ChangeNotifierProvider<LanguageController>(
            create: (_) => LanguageController()),
        // The active design (theme). A singleton so AppColors can read it
        // without a BuildContext; provided here for widgets that want to
        // watch/apply it (e.g. the Admin Panel theme picker).
        ChangeNotifierProvider<ThemeController>.value(
            value: ThemeController.instance),
        // App-level live session (support/demo/group/call): survives
        // navigation, drives the shell pill + reconnect banner.
        ChangeNotifierProvider<LiveController>.value(
            value: LiveController.instance),
        ChangeNotifierProvider<AuthProvider>(
          create: (ctx) =>
              AuthProvider(ctx.read<ApiService>())..restoreSession(),
        ),
      ],
      // Rebuild the whole app when the design changes so every screen
      // re-reads its colors from the new palette at once; the scaffold
      // background cross-fades via GradientScaffold's AnimatedContainer.
      child: AnimatedBuilder(
        animation: ThemeController.instance,
        builder: (context, _) => MaterialApp(
          navigatorKey: PushNotifications.navigatorKey,
          title: 'Data entry Homework',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark,
          home: const _`ActivationSection,
        ),
      ),
    );
  }
}

/// Decides the first screen: splash while the saved session is restored,
/// then the Telegram join gate (which hands over to the main shell once
/// the user passes, or immediately for admins / when the gate is off),
/// otherwise the Get Started flow.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isRestoring) return const SplashScreen();
    if (auth.isLoggedIn) {
      // Keyed by user so a different account re-runs the gate check.
      return TelegramGate(key: ValueKey(auth.user!.id));
    }
    return const SplashScreen(showGetStarted: true);
  }
}
