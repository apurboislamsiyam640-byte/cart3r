import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../models/ads_config.dart';
import '../services/api_service.dart';
import '../services/local_store.dart';
import '../theme/app_theme.dart';

/// Per-device daily banner-impression cap (Admin → Ads → daily limit).
///
/// The count lives in [LocalStore] as a date + count pair, so it
/// survives restarts and resets itself on the next calendar day.
/// Each FRESH banner mount consumes exactly one impression (rebuilds
/// of the same mounted banner never recount; leaving and re-entering
/// a screen, or pull-to-refresh, mounts fresh and counts again).
/// Limit 0 (or negative) means unlimited and consumes nothing.
/// Simultaneous mounts are serialized so two banners appearing in the
/// same frame can never both slip past the last allowed impression.
class AdDailyLimit {
  AdDailyLimit._();

  static const _dateKey = 'cart3r_ad_banner_date';
  static const _countKey = 'cart3r_ad_banner_count';
  static Future<void> _chain = Future<void>.value();

  /// True when this mount may show (and has consumed one impression).
  static Future<bool> tryConsume(int limit) {
    if (limit <= 0) return Future<bool>.value(true);
    final result = _chain.then((_) => _consume(limit));
    // Keep the chain alive whatever happens; errors fail open below.
    _chain = result.then((_) {}, onError: (_) {});
    return result;
  }

  static Future<bool> _consume(int limit) async {
    try {
      final now = DateTime.now();
      final today =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final storedDate = await LocalStore.get(_dateKey);
      var count = 0;
      if (storedDate == today) {
        count = int.tryParse(await LocalStore.get(_countKey) ?? '') ?? 0;
      }
      if (count >= limit) return false;
      await LocalStore.set(_dateKey, today);
      await LocalStore.set(_countKey, '${count + 1}');
      return true;
    } catch (_) {
      // Storage trouble must never break a screen over an ad.
      return true;
    }
  }
}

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

  /// Per-device daily impression cap (0 = unlimited). This mount
  /// consumes one impression; over the cap the slot renders nothing.
  final int dailyLimit;

  /// Gaps rendered only when the banner actually shows, so a hidden /
  /// over-limit slot leaves no blank space behind.
  final double topSpacing;
  final double bottomSpacing;

  const AdBannerWidget({
    super.key,
    required this.code,
    this.dailyLimit = 0,
    this.topSpacing = 0,
    this.bottomSpacing = 0,
  });

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  WebViewController? _controller;
  bool _failed = false;

  /// Null while the daily-limit check runs (slot stays collapsed so an
  /// over-limit banner never flashes), then whether this mount may show.
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    final code = widget.code.trim();
    if (code.isEmpty) {
      _allowed = false;
      return;
    }
    if (widget.dailyLimit <= 0) {
      _allowed = true;
    } else {
      // Exactly once per fresh mount — initState, never build().
      AdDailyLimit.tryConsume(widget.dailyLimit).then((ok) {
        if (mounted) setState(() => _allowed = ok);
      });
    }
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
    if (controller == null || _failed || _allowed != true) {
      return const SizedBox.shrink();
    }
    final lang = context.watch<LanguageController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.topSpacing > 0) SizedBox(height: widget.topSpacing),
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
        if (widget.bottomSpacing > 0) SizedBox(height: widget.bottomSpacing),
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
    // Master switch + this section's switch + a code must all be on.
    if (ads == null || !ads.shouldShow(widget.slot)) {
      return const SizedBox.shrink();
    }
    return AdBannerWidget(
      code: ads.bannerFor(widget.slot),
      dailyLimit: ads.dailyLimit,
      topSpacing: widget.topSpacing,
      bottomSpacing: 14,
    );
  }
}
