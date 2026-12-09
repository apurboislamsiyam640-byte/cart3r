import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/home_layout.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: arrange the Home screen — drag sections up/down to reorder them
/// and switch any section off to hide it. The layout is stored on the
/// SERVER (PUT /admin/settings, key `home_layout`) and the app reads it
/// back via GET /settings, so changes reach every user without a new APK.
class AdminHomeLayoutScreen extends StatefulWidget {
  const AdminHomeLayoutScreen({super.key});

  @override
  State<AdminHomeLayoutScreen> createState() => _AdminHomeLayoutScreenState();
}

class _AdminHomeLayoutScreenState extends State<AdminHomeLayoutScreen> {
  List<HomeSectionSetting> _layout = HomeLayout.defaults;
  bool _loading = true;
  bool _saving = false;

  static const _icons = <String, IconData>{
    'header': Icons.view_day_outlined,
    'notice': Icons.campaign_outlined,
    'banner': Icons.celebration_outlined,
    'balance': Icons.account_balance_wallet_outlined,
    'welcome_bonus': Icons.card_giftcard_outlined,
    'quick_actions': Icons.bolt_outlined,
    'more_tasks': Icons.format_list_bulleted,
    'progress': Icons.show_chart,
    'invite': Icons.group_add_outlined,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await context.read<ApiService>().adminGetSettings();
      if (!mounted) return;
      setState(() {
        _layout = HomeLayout.resolve(HomeLayout.parse(s['home_layout']));
      });
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _layout.removeAt(oldIndex);
      _layout.insert(newIndex, item);
    });
  }

  void _resetToDefault() {
    setState(() => _layout = HomeLayout.defaults);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminUpdateSettings({
        'home_layout': _layout.map((e) => e.toJson()).toList(),
      });
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t(
                'হোম স্ক্রিনের সাজানো সংরক্ষিত হয়েছে। অ্যাপ আপডেট ছাড়াই সব ইউজারের হোম স্ক্রিনে দেখা যাবে।',
                'Home layout saved. It will appear on every user\'s Home screen without an app update.'));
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
          title: Text(lang.t('হোম স্ক্রিন সাজাও', 'Arrange Home Screen'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: GlassCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.info_outline,
                              color: AppColors.electricBlue),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              lang.t(
                                  'হ্যান্ডল (☰) ধরে টেনে সেকশনগুলো উপর-নিচে সাজান, আর সুইচ বন্ধ করে যেকোনো সেকশন লুকিয়ে দিন। সেভ করলেই সব ইউজারের হোম স্ক্রিন বদলে যাবে — নতুন APK লাগবে না।',
                                  'Drag the handle (☰) to move sections up or down, and turn a switch off to hide a section. Saving changes every user\'s Home screen — no new APK needed.'),
                              style: const TextStyle(height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      itemCount: _layout.length,
                      onReorder: _onReorder,
                      buildDefaultDragHandles: false,
                      itemBuilder: (context, index) {
                        final item = _layout[index];
                        final def = HomeLayout.defOf(item.id);
                        return Padding(
                          key: ValueKey(item.id),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GlassCard(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 6),
                            child: Row(
                              children: [
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Icon(Icons.drag_handle,
                                        color: AppColors.textMuted),
                                  ),
                                ),
                                Icon(_icons[item.id] ?? Icons.widgets_outlined,
                                    color: AppColors.electricBlue),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    lang.t(def?.nameBn ?? item.id,
                                        def?.nameEn ?? item.id),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Switch(
                                  value: item.visible,
                                  onChanged: (v) => setState(() => _layout[
                                      index] = item.copyWith(visible: v)),
                                  activeColor: AppColors.electricBlue,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _resetToDefault,
                          icon: const Icon(Icons.restart_alt, size: 19),
                          label: Text(lang.t(
                              'ডিফল্ট সাজানো ফিরিয়ে আনুন', 'Reset to Default')),
                        ),
                        const SizedBox(height: 10),
                        GradientButton(
                          label: lang.t('সেভ করুন', 'Save'),
                          loading: _saving,
                          onPressed: _saving ? null : _save,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
