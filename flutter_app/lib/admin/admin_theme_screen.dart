import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: pick the app's design (theme). The app ships with seven built-in
/// designs; the active id is stored on the SERVER (PUT /admin/settings,
/// key `app_theme`) and every app reads it back via GET /settings, so the
/// design changes for all users without a new APK. Picking a design here
/// also applies it on this device immediately, so the owner sees the
/// result right away.
class AdminThemeScreen extends StatefulWidget {
  const AdminThemeScreen({super.key});

  @override
  State<AdminThemeScreen> createState() => _AdminThemeScreenState();
}

class _AdminThemeScreenState extends State<AdminThemeScreen> {
  String _activeId = ThemeController.instance.paletteId;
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
      final raw = s['app_theme']?.toString();
      setState(() {
        if (AppPalettes.isValid(raw)) _activeId = raw!;
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick(AppPalette palette) async {
    if (_saving || palette.id == _activeId) return;
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('ডিজাইন বদলাবেন?', 'Change design?')),
        content: Text(lang.t(
          '“${palette.nameBn}” ডিজাইনটি সিলেক্ট করলে সব ইউজারের অ্যাপে এই ডিজাইন হয়ে যাবে।',
          'Selecting “${palette.nameEn}” will switch every user\'s app to this design.',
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
          .adminUpdateSettings({'app_theme': palette.id});
      // Apply locally too, so the owner sees the new design instantly
      // (other devices pick it up on their next settings fetch).
      ThemeController.instance.setTheme(palette.id);
      if (mounted) {
        setState(() => _activeId = palette.id);
        showMessage(
            context,
            lang.t('ডিজাইন বদলানো হয়েছে — সবার অ্যাপে এখন এই ডিজাইন দেখাবে।',
                'Design changed — every app will now use this design.'));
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
      appBar: AppBar(
          title: Text(lang.t('ডিজাইন / থিম', 'Design / Theme'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    lang.t(
                      'যে ডিজাইনটা সিলেক্ট করবেন, সব ইউজারের অ্যাপে সেটাই দেখাবে — নতুন আপডেট লাগবে না।',
                      'Whichever design you select will appear in every user\'s app — no update needed.',
                    ),
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 14),
                  for (final palette in AppPalettes.all) ...[
                    _ThemeCard(
                      palette: palette,
                      active: palette.id == _activeId,
                      onTap: _saving ? null : () => _pick(palette),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_saving)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
      ),
    );
  }
}

/// One design option: a mini app preview (background gradient with a
/// gradient button chip) drawn in the palette's own colors, its names,
/// and a "চালু আছে" mark when it is the active design.
class _ThemeCard extends StatelessWidget {
  final AppPalette palette;
  final bool active;
  final VoidCallback? onTap;

  const _ThemeCard({
    required this.palette,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GlassCard(
      onTap: onTap,
      borderColor: active ? AppColors.green.withOpacity(0.6) : null,
      child: Row(
        children: [
          // Mini screen preview in this design's own colors.
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              gradient: palette.backgroundGradient,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.18)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 38,
                  height: 15,
                  decoration: BoxDecoration(
                    gradient: palette.balanceGradient,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 30,
                  height: 11,
                  decoration: BoxDecoration(
                    gradient: palette.primaryGradient,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(palette.nameBn,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(palette.nameEn,
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5)),
              ],
            ),
          ),
          if (active) ...[
            StatusPill(
              label: lang.t('চালু আছে', 'Active'),
              color: AppColors.green,
            ),
            const SizedBox(width: 6),
            const Icon(Icons.check_circle, color: AppColors.green, size: 22),
          ] else
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
        ],
      ),
    );
  }
}
