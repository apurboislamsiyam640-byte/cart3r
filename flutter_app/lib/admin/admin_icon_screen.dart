import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../icons/app_icons.dart';
import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/app_icon_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: pick the phone launcher icon. The app ships with 22 built-in
/// icons (the default Crown+C, the owner's 11 designs, and 10 ready-made
/// ones); the active id is stored on the SERVER (PUT /admin/settings,
/// key `app_icon`) and every app reads it back via GET /settings, so the
/// icon changes for all users without a new APK. Picking an icon here
/// also applies it on this device immediately, so the owner sees the
/// result right away (his own phone's launcher updates; other phones
/// pick it up on their next settings fetch).
///
/// Note for the owner: a phone launcher may round/crop the icon, and on
/// some phones the new icon appears only after going back to the home
/// screen. The app itself is never removed — it only changes its picture.
class AdminIconScreen extends StatefulWidget {
  const AdminIconScreen({super.key});

  @override
  State<AdminIconScreen> createState() => _AdminIconScreenState();
}

class _AdminIconScreenState extends State<AdminIconScreen> {
  String _activeId = AppIconController.instance.iconId;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      final raw = s['app_icon']?.toString();
      setState(() {
        if (AppIcons.isValid(raw)) _activeId = raw!;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick(AppIconOption option) async {
    if (_saving || option.id == _activeId) return;
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('আইকন বদলাবেন?', 'Change icon?')),
        content: Text(lang.t(
          '“${option.nameBn}” আইকনটি সিলেক্ট করলে সব ইউজারের ফোনে অ্যাপের আইকন এটাই হয়ে যাবে।',
          'Selecting the “${option.nameEn}” icon will change the app icon on every user\'s phone.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(lang.t('বাতিল', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(lang.t('নিশ্চিত করুন', 'Confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await context
          .read<ApiService>()
          .adminUpdateSettings({'app_icon': option.id});
      // Apply locally too, so the owner sees the new icon instantly
      // (other devices pick it up on their next settings fetch).
      await AppIconController.instance.setIcon(option.id);
      if (mounted) {
        setState(() => _activeId = option.id);
        showMessage(
            context,
            lang.t('আইকন বদলানো হয়েছে — সবার ফোনে এখন এই আইকন দেখাবে। হোম স্ক্রিনে গিয়ে দেখুন।',
                'Icon changed — every phone will now show this icon. Check your home screen.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('অ্যাপ আইকন', 'App Icon'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    lang.t(
                      'যে আইকনটা সিলেক্ট করবেন, সব ইউজারের ফোনে সেটাই দেখাবে — নতুন আপডেট লাগবে না। পরিষ্কার ডিজাইনের আইকন ছোট সাইজে সবচেয়ে ভালো দেখায়।',
                      'Whichever icon you select will appear on every user\'s phone — no update needed. Clean designs look best at small size.',
                    ),
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lang.t(
                      'প্রথম ১১টি আপনার পাঠানো ডিজাইন, পরের ১০টি রেডিমেড।',
                      'The first 11 are your designs, the next 10 are ready-made.',
                      ),
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.78,
                    children: [
                      for (final option in AppIcons.all)
                        _IconCard(
                          option: option,
                          active: option.id == _activeId,
                          onTap: _saving ? null : () => _pick(option),
                        ),
                    ],
                  ),
                  if (_saving)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    lang.t(
                      'কোনো ফোনে আইকন সাথে সাথে না বদলালে হোম স্ক্রিনে গিয়ে একবার দেখুন — অ্যাপ ডিলিট হবে না, শুধু ছবিটা বদলাবে।',
                      'If an icon does not change at once on some phone, check the home screen — the app is never deleted, only its picture changes.',
                    ),
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
                  ),
                ],
              ),
      ),
    );
  }
}

/// One icon option: the icon picture itself, its names, and a
/// "চালু আছে" mark when it is the active icon.
class _IconCard extends StatelessWidget {
  final AppIconOption option;
  final bool active;
  final VoidCallback? onTap;

  const _IconCard({
    required this.option,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GlassCard(
      onTap: onTap,
      borderColor: active ? AppColors.green.withOpacity(0.6) : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset(
              option.asset,
              width: 64,
              height: 64,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 64,
                height: 64,
                color: AppColors.navyCard,
                child: const Icon(Icons.image_not_supported,
                    color: AppColors.textMuted),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            option.nameBn,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            option.nameEn,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          if (active) ...[
            const SizedBox(height: 6),
            StatusPill(
              label: lang.t('চালু আছে', 'Active'),
              color: AppColors.green,
            ),
          ],
        ],
      ),
    );
  }
}
