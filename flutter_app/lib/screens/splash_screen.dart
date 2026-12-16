import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/helicopter_entrance.dart';
import 'login_screen.dart';
import 'register_screen.dart';

/// Splash / Get Started screen (first reference screenshot).
class SplashScreen extends StatelessWidget {
  final bool showGetStarted;
  const SplashScreen({super.key, this.showGetStarted = false});

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              if (showGetStarted) const HelicopterEntrance(height: 160),
              const Cart3rLogo(size: 110),
              const SizedBox(height: 28),
              const Text(
                'স্মার্টভাবে কাজ করুন...\nবেশি আয় করুন...',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              const _FeatureLine('টাস্ক সম্পূর্ণ করুন'),
              const _FeatureLine('টাকা আয় করুন'),
              const _FeatureLine('সহজে উইথড্র করুন'),
              const Spacer(),
              if (showGetStarted) ...[
                GradientButton(
                  label: 'শুরু করুন',
                  icon: Icons.arrow_forward,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const RegisterScreen()),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  child: Text('আগে থেকেই অ্যাকাউন্ট আছে? লগইন করুন',
                      style: TextStyle(color: AppColors.electricBlue)),
                ),
              ] else
                CircularProgressIndicator(
                    color: AppColors.electricBlue),
              const SizedBox(height: 14),
              const Text('Powered by Data entry Homework',
                  style:
                      TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  final String text;
  const _FeatureLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, color: AppColors.green, size: 19),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }
}
