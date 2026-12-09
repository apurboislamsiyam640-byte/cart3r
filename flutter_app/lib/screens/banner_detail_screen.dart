import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/banner_item.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Full view of one Home banner: big image, the admin's notice text below
/// it, and a bottom button that opens the admin-set link. Opened by
/// tapping a banner in the Home carousel. Display-only — nothing here
/// blocks or changes the user's work.
class BannerDetailScreen extends StatelessWidget {
  final BannerItem banner;
  const BannerDetailScreen({super.key, required this.banner});

  Future<void> _openLink(BuildContext context) async {
    final lang = context.read<LanguageController>();
    final uri = Uri.tryParse(banner.linkUrl);
    var ok = false;
    if (uri != null) {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!ok && context.mounted) {
      showMessage(
          context,
          lang.t('লিংকটি খোলা যায়নি।', 'Could not open the link.'),
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final bytes = banner.imageBytes;
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('নোটিশ', 'Notice'))),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: bytes != null
                          ? Image.memory(bytes,
                              width: double.infinity, fit: BoxFit.cover)
                          : Container(
                              height: 200,
                              color: Colors.white.withOpacity(0.06),
                              child: const Icon(Icons.image_not_supported,
                                  color: AppColors.textMuted, size: 40),
                            ),
                    ),
                    if (banner.text.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(banner.text,
                          style: const TextStyle(fontSize: 15, height: 1.55)),
                    ],
                  ],
                ),
              ),
            ),
            if (banner.linkUrl.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: GradientButton(
                  label: banner.buttonText,
                  icon: Icons.open_in_new,
                  onPressed: () => _openLink(context),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
