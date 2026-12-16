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

/// Global "reload ads now" signal. Pull-to-refresh handlers and tab
/// re-entry bump this; every mounted banner reloads its code and
/// AdSlotBanner refetches settings, so a refresh really shows a
/// fresh ad instead of the stale (often blank) WebView from before.
class AdRefresh {
  AdRefresh._();
  static final ValueNotifier<int> generation = ValueNotifier<int>(0);
  static void bump() => generation.value++;
}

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

class _AdBannerWidgetState extends State<AdBannerWidget>
    with WidgetsBindingObserver {
  WebViewController? _controller;
  bool _failed = false;
  bool _hasContent = false;
  Timer? _collapseTimer;
  int _loadSerial = 0;

  double get _height {
    // Adsterra snippets carry height (atOptions height:90 etc).
    final m = RegExp(r'height\s*[:=]\s*(\d{2,3})')
        .firstMatch(widget.code);
    final h = double.tryParse(m?.group(1) ?? '') ?? 100;
    return h.clamp(50, 250).toDouble();
  }

  /// Null while the daily-limit check runs (slot stays collapsed so an
  /// over-limit banner never flashes), then whether this mount may show.
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AdRefresh.generation.addListener(_onRefreshSignal);
    _checkLimit();
    _createAndLoad();
  }

  @override
  void didUpdateWidget(AdBannerWidget old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code || old.dailyLimit != widget.dailyLimit) {
      _checkLimit();
      _load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  void _onRefreshSignal() => _load();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AdRefresh.generation.removeListener(_onRefreshSignal);
    _collapseTimer?.cancel();
    super.dispose();
  }

  void _checkLimit() {
    if (widget.code.trim().isEmpty) {
      _allowed = false;
    } else if (widget.dailyLimit <= 0) {
      _allowed = true; // 0 = truly unlimited, never consumes
    } else {
      AdDailyLimit.tryConsume(widget.dailyLimit).then((ok) {
        if (mounted) setState(() => _allowed = ok);
      });
    }
  }

  String get _html {
    final code = widget.code.trim();
    // Watchdog script: report when real ad content (iframe/img/canvas
    // with size, or non-empty visible nodes) appears, so a no-fill
    // slot collapses instead of showing an empty dark box.
    return '<!doctype html><html><head>'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        '<style>html,body{margin:0;padding:0;background:transparent;'
        'display:flex;justify-content:center;align-items:center;'
        'overflow:hidden}img,iframe{max-width:100%}</style></head><body>'
        '$code'
        '<script>(function(){var sent=false;function check(){if(sent)return;'
        'var els=document.querySelectorAll("iframe,img,canvas,video,a,div");'
        'for(var i=0;i<els.length;i++){var r=els[i].getBoundingClientRect();'
        'if(r.width>40&&r.height>20){sent=true;'
        'try{AdWatch.postMessage("ok")}catch(e){}return}}'
        'if(document.body&&document.body.innerText.trim().length>3){'
        'sent=true;try{AdWatch.postMessage("ok")}catch(e){}}}'
        'setInterval(check,400);check();})();</script>'
        '</body></html>';
  }

  void _armCollapseTimer() {
    _collapseTimer?.cancel();
    final serial = _loadSerial;
    _collapseTimer = Timer(const Duration(seconds: 9), () {
      if (mounted && serial == _loadSerial && !_hasContent) {
        setState(() => _failed = true);
      }
    });
  }

  void _load() {
    final c = _controller;
    if (c == null || widget.code.trim().isEmpty) return;
    _loadSerial++;
    if (mounted) {
      setState(() {
        _failed = false;
        _hasContent = false;
      });
    }
    _armCollapseTimer();
    c.loadHtmlString(_html, baseUrl: 'https://cart3r-three.vercel.app/');
  }

  void _createAndLoad() {
    if (widget.code.trim().isEmpty) return;
    try {
      final controller = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0x00000000))
        ..addJavaScriptChannel('AdWatch', onMessageReceived: (_) {
          if (mounted && !_hasContent) {
            setState(() {
              _hasContent = true;
              _failed = false;
            });
          }
        })
        ..setNavigationDelegate(
          NavigationDelegate(
            onNavigationRequest: (request) {
              final url = request.url;
              // Subframe (iframe) loads ARE the ad creative — always
              // allow them. Only a MAIN-frame http(s) navigation is
              // an ad click: open externally, keep app in place.
              if (!request.isMainFrame) {
                return NavigationDecision.navigate;
              }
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
              if (error.isForMainFrame == true && mounted) {
                setState(() => _failed = true);
              }
            },
          ),
        );
      _controller = controller;
      _loadSerial++;
      _armCollapseTimer();
      controller.loadHtmlString(_html,
          baseUrl: 'https://cart3r-three.vercel.app/');
    } catch (_) {
      _failed = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || _allowed != true) {
      return const SizedBox.shrink();
    }
    if (_failed || !_hasContent) {
      // Keep WebView mounted (it must load to report content) but
      // invisible + zero height: no empty dark box on screen.
      return SizedBox(
        height: 0,
        child: OverflowBox(
          maxHeight: _height,
          child: WebViewWidget(controller: controller),
        ),
      );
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
            height: _height,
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
    AdRefresh.generation.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    AdRefresh.generation.removeListener(_load);
    super.dispose();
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
      key: ValueKey('ad-${widget.slot}-${ads.bannerFor(widget.slot).hashCode}'),
      code: ads.bannerFor(widget.slot),
      dailyLimit: ads.dailyLimit,
      topSpacing: widget.topSpacing,
      bottomSpacing: 14,
    );
  }
}
