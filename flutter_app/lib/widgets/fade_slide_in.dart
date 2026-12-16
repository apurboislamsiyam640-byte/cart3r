import 'dart:async';

import 'package:flutter/material.dart';

/// One-shot entrance animation: the child fades in while sliding up a
/// few pixels. Give siblings increasing [delay]s for a staggered cascade
/// (e.g. Home sections, task rows, wallet cards).
///
/// The animation runs once when the widget is first mounted; state is
/// kept across rebuilds as long as the widget keeps its position/key, so
/// data refreshes do not replay it. Battery-friendly: a single short
/// controller per widget, always disposed, nothing loops.
class FadeSlideIn extends StatefulWidget {
  final Widget child;

  /// How long to wait before starting (stagger offset).
  final Duration delay;

  /// Vertical distance (logical px) the child travels while fading in.
  final double offset;

  final Duration duration;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 16,
    this.duration = const Duration(milliseconds: 450),
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);
        // Opacity floor keeps text clearly readable throughout;
        // motion (slide + slight scale) carries the animation.
        return Opacity(
          opacity: 0.45 + 0.55 * t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * widget.offset),
            child: Transform.scale(scale: 0.985 + 0.015 * t, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}
