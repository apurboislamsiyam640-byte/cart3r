import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/ads_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// A visible banner ad in a fixed slot.
///
/// Renders the owner's pasted Adsterra banner/native code (Admin Panel →
/// বিজ্ঞাপন (Ads)) inside a small WebView: the code is a web snippet, so it
/// runs in a real web page, wrapped in a minimal HTML document. The slot is
/// clearly labeled "বিজ্ঞাপন / Ad". If the user taps the ad, the destination
/// opens in the external browser — the WebView itself never navigates away.
/// An empty code (or a failed load) renders nothing at all.
class AdBannerWidget extends StatefulWidget {
  /// The pasted ad code (HTML/JS snippet) for this slot.
  final String code;

  const AdBannerWidget({super.key, required this.code});

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  WebViewController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final code = widget.code.trim();
    if (code.isEmpty) return;
    final html = '<!doctype html><html><head>'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        '</head><body style="margin:0;display:flex;justify-content:center;'
        'align-items:center;background:transparent">$code</body></html>';
    final WebViewController controller;
    try {
      controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0x00000000))
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final url = request.url;
              // The initial document load (about:blank / data:) is the ad
              // itself — let it through. Any real http(s) navigation after
              // that is an ad click: hand it to the external browser and
              // keep the app where it is.
              if (url.startsWith('http://') || url.startsWith('https://')) {
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                return NavigationDecision.prevent;
              }
              return NavigationDecision.navigate;
            },
            onWebResourceError: (error) {
              // A failed main-frame load collapses the slot silently instead
              // of leaving a broken box on screen.
              if (error.isForMainFrame == true && mounted) {
                setState(() => _failed = true);
              }
            },
          ),
        )
        // baseUrl gives protocol-relative ad script URLs (//cdn…) an https
        // scheme to resolve against.
        ..loadHtmlString(html, baseUrl: 'https://localhost/');
    } catch (_) {
      // No usable WebView on this device: collapse the slot. An ad must
      // never take the screen down with it.
      _failed = true;
      return;
    }
    _controller = controller;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || _failed) return const SizedBox.shrink();
    final lang = context.watch<LanguageController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Text(
            lang.t('বিজ্ঞাপন', 'Ad'),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 110,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.04),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.10)),
            ),
            child: WebViewWidget(controller: controller),
          ),
        ),
      ],
    );
  }
}

/// Self-loading banner for one slot ('tasks' | 'wallet' | 'profile'),
/// for screens that do not already fetch app settings. Fetches settings
/// once, then shows [AdBannerWidget] only when ads are enabled and the
/// slot has a code; otherwise renders nothing at all (including its
/// spacing, so ad-free screens keep their exact original layout).
class AdSlotBanner extends StatefulWidget {
  final String slot;

  /// Gap inserted above the banner when (and only when) it renders.
  final double topSpacing;

  const AdSlotBanner({super.key, required this.slot, this.topSpacing = 0});

  @override
  State<AdSlotBanner> createState() => _AdSlotBannerState();
}

class _AdSlotBannerState extends State<AdSlotBanner> {
  AdsConfig? _ads;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final settings = await context.read<ApiService>().settings();
      if (mounted) setState(() => _ads = settings.ads);
    } catch (_) {
      // Ads are optional decoration — a failed fetch just means no banner.
    }
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null || !ads.enabled) return const SizedBox.shrink();
    final code = ads.bannerFor(widget.slot);
    if (code.trim().isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.topSpacing > 0) SizedBox(height: widget.topSpacing),
        AdBannerWidget(code: code),
        const SizedBox(height: 14),
      ],
    );
  }
}
