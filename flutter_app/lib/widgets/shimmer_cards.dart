import 'package:flutter/material.dart';

/// Lightweight loading shimmer: soft placeholder cards with a moving
/// highlight. One short repeating controller, no blur over real text
/// (placeholders only), cheap on low-end phones.
class ShimmerCards extends StatefulWidget {
  final int count;
  const ShimmerCards({super.key, this.count = 4});

  @override
  State<ShimmerCards> createState() => _ShimmerCardsState();
}

class _ShimmerCardsState extends State<ShimmerCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _c.value;
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: List.generate(widget.count, (i) {
            final phase = (t + i * 0.12) % 1.0;
            final glow = 0.05 + 0.07 * (1 - (phase * 2 - 1).abs());
            return Container(
              height: 92,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(glow),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.10)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(140, glow),
                  const SizedBox(height: 12),
                  _bar(220, glow),
                  const SizedBox(height: 10),
                  _bar(90, glow),
                ],
              ),
            );
            }),
          ),
        );
      },
    );
  }

  Widget _bar(double w, double glow) => Container(
        width: w,
        height: 12,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(glow + 0.05),
          borderRadius: BorderRadius.circular(6),
        ),
      );
}
