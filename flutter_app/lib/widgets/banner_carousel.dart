import 'dart:async';

import 'package:flutter/material.dart';

import '../models/banner_item.dart';
import '../screens/banner_detail_screen.dart';
import '../theme/app_theme.dart';

/// Auto-sliding banner carousel for the Home dashboard.
///
/// Banners advance on their own every ~4 seconds and can also be swiped
/// by hand (a manual swipe pauses auto-advance briefly so the user can
/// look in peace). Dot indicators sit over the bottom of the image.
/// Tapping a banner opens its detail view (big image + notice text +
/// link button). Display-only: the carousel never blocks any work.
class BannerCarousel extends StatefulWidget {
  final List<BannerItem> banners;
  const BannerCarousel({super.key, required this.banners});

  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  static const _autoAdvance = Duration(seconds: 4);
  static const _swipePause = Duration(seconds: 10);

  final _controller = PageController();
  Timer? _timer;
  int _page = 0;

  /// True while the current page change is driven by the auto-advance
  /// timer (so onPageChanged does not mistake it for a manual swipe).
  bool _autoAdvancing = false;

  @override
  void initState() {
    super.initState();
    _restartTimer(_autoAdvance);
  }

  @override
  void didUpdateWidget(BannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.banners.length != oldWidget.banners.length) {
      if (_page >= widget.banners.length) _page = 0;
      _restartTimer(_autoAdvance);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _restartTimer(Duration initialDelay) {
    _timer?.cancel();
    if (widget.banners.length < 2) return;
    _timer = Timer(initialDelay, () {
      if (!mounted) return;
      final next = (_page + 1) % widget.banners.length;
      _autoAdvancing = true;
      _controller.animateToPage(next,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut);
      // onPageChanged updates _page; keep the regular cadence going.
      _restartTimer(_autoAdvance);
    });
  }

  void _openDetail(BannerItem banner) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BannerDetailScreen(banner: banner)));
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();
    // Subtle entrance: fade + slight rise the first time it appears.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(offset: Offset(0, 10 * (1 - value)), child: child),
      ),
      child: AspectRatio(
        aspectRatio: 16 / 7,
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: PageView.builder(
                  controller: _controller,
                  itemCount: banners.length,
                  onPageChanged: (i) {
                    setState(() => _page = i);
                    if (_autoAdvancing) {
                      // Timer-driven change: the timer callback already
                      // scheduled the next advance at the normal cadence.
                      _autoAdvancing = false;
                    } else {
                      // Manual swipe: pause auto-advance for a while.
                      _restartTimer(_swipePause);
                    }
                  },
                  itemBuilder: (context, i) {
                    final banner = banners[i];
                    final bytes = banner.imageBytes;
                    return GestureDetector(
                      onTap: () => _openDetail(banner),
                      child: bytes != null
                          ? Image.memory(bytes,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity)
                          : Container(
                              color: Colors.white.withOpacity(0.06),
                              child: const Icon(Icons.image_not_supported,
                                  color: AppColors.textMuted, size: 36),
                            ),
                    );
                  },
                ),
              ),
            ),
            if (banners.length > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 8,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < banners.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: i == _page
                              ? Colors.white
                              : Colors.white.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withOpacity(0.35),
                                blurRadius: 4),
                          ],
                        ),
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
