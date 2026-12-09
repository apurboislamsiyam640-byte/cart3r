import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';

/// Sponsored break ("স্পনসরড বিরতি"): a VISIBLE full-screen sponsored page,
/// shown at natural break points (app open, after a task submission) — the
/// same pattern VPN apps use when they show an ad after connecting.
///
/// The page is clearly labeled "বিজ্ঞাপন", and the user closes it with the
/// ✕ button, which activates after a short 3-second countdown. Nothing is
/// hidden and the back button cannot dismiss it early — the ✕ is the only
/// way out, exactly like a normal interstitial ad.
class SponsoredBreakScreen extends StatefulWidget {
  /// The sponsored page URL (usually the owner's Direct Link).
  final String url;

  const SponsoredBreakScreen({super.key, required this.url});

  @override
  State<SponsoredBreakScreen> createState() => _SponsoredBreakScreenState();
}

class _SponsoredBreakScreenState extends State<SponsoredBreakScreen> {
  late final WebViewController _controller;
  Timer? _timer;
  int _secondsLeft = 3;

  bool get _canClose => _secondsLeft <= 0;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.navy)
      ..loadRequest(Uri.parse(widget.url));
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _secondsLeft -= 1);
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return PopScope(
      // No back-button dismissal: the break ends only via the ✕ button
      // (after the countdown), like a standard interstitial ad.
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.navy,
        body: SafeArea(
          child: Column(
            children: [
              // ---- Top bar: label + close ----
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.10),
                        borderRadius: BorderRadius.circular(999),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.22)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.campaign_outlined,
                              size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 6),
                          Text(
                            lang.t('বিজ্ঞাপন', 'Advertisement'),
                            style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Material(
                      color: Colors.white.withOpacity(_canClose ? 0.14 : 0.06),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _canClose
                            ? () => Navigator.of(context).pop()
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.close,
                                  size: 19,
                                  color: _canClose
                                      ? Colors.white
                                      : AppColors.textMuted),
                              if (!_canClose) ...[
                                const SizedBox(width: 3),
                                Text('$_secondsLeft',
                                    style: const TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ---- Sponsored page ----
              Expanded(child: WebViewWidget(controller: _controller)),
            ],
          ),
        ),
      ),
    );
  }
}
