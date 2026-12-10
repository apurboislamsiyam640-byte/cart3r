import 'package:flutter/material.dart';

import '../models/task_model.dart';
import '../theme/app_theme.dart';
import 'brand_badge.dart';
import 'common_widgets.dart';

/// Shows the animated "শীঘ্রই আসছে" explanation dialog used by both the
/// Coming Soon cards and the Coming Soon list rows.
void showComingSoonDialog(
  BuildContext context, {
  required TaskCategory category,
  required Color color,
}) {
  showDialog<void>(
    context: context,
    builder: (ctx) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) =>
          Transform.scale(scale: scale, child: child),
      child: AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.rocket_launch, size: 44, color: color),
            const SizedBox(height: 12),
            Text('${category.labelBn} — শীঘ্রই আসছে!',
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'এই ধরনের টাস্ক এখনো চালু হয়নি। আপাতত শুধু ডাটা এন্ট্রি টাস্কই করা যাবে। চালু হলে নোটিফিকেশনে জানিয়ে দেওয়া হবে।',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ঠিক আছে'),
          ),
        ],
      ),
    ),
  );
}

/// List-row version of the Coming Soon card, matching the samples:
/// icon tile, title, subtitle and a neon "Coming Soon" pill on the right.
class ComingSoonRow extends StatelessWidget {
  final TaskCategory category;
  final IconData icon;
  final Color color;
  final String? subtitle;

  const ComingSoonRow({
    super.key,
    required this.category,
    required this.icon,
    required this.color,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        onTap: () => showComingSoonDialog(context,
            category: category, color: color),
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 44, iconSize: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.labelBn,
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700)),
                  Text(subtitle ?? 'শীঘ্রই আসছে',
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            const ShimmerBadge(),
          ],
        ),
      ),
    );
  }
}

/// Animated "Coming Soon" category card.
///
/// Survey / Video / App Install / Image Tagging are NOT live at launch —
/// only Data Entry is. These cards pulse with a soft neon glow, the badge
/// shimmers, and tapping one shows a small animated "শীঘ্রই আসছে" message
/// instead of opening a task.
class ComingSoonCard extends StatefulWidget {
  final TaskCategory category;
  final IconData icon;
  final Color color;

  const ComingSoonCard({
    super.key,
    required this.category,
    required this.icon,
    required this.color,
  });

  @override
  State<ComingSoonCard> createState() => _ComingSoonCardState();
}

class _ComingSoonCardState extends State<ComingSoonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _showComingSoonMessage() {
    showComingSoonDialog(context,
        category: widget.category, color: widget.color);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final glow = 0.25 + (_controller.value * 0.45);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: widget.color.withOpacity(glow),
                blurRadius: 18 + (_controller.value * 10),
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        );
      },
      child: InkWell(
        onTap: _showComingSoonMessage,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: widget.color.withOpacity(0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: widget.color.withOpacity(0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(widget.icon, color: widget.color, size: 30),
              const SizedBox(height: 10),
              Text(widget.category.labelBn,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const ShimmerBadge(),
            ],
          ),
        ),
      ),
    );
  }
}

/// "শীঘ্রই আসছে" badge with a moving shimmer highlight + gentle pulse.
class ShimmerBadge extends StatefulWidget {
  /// Badge text. Defaults to the Bengali "শীঘ্রই আসছে"; the social task
  /// rows pass the English "Coming Soon" at the owner's request.
  final String label;

  const ShimmerBadge({super.key, this.label = 'শীঘ্রই আসছে'});

  @override
  State<ShimmerBadge> createState() => _ShimmerBadgeState();
}

class _ShimmerBadgeState extends State<ShimmerBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final pulse = 0.92 + (0.08 * (t < 0.5 ? t * 2 : (1 - t) * 2));
        return Transform.scale(
          scale: pulse,
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                // Shimmer sweep: a bright band travels across the badge.
                // (Theme accents, so the badge follows the active design.)
                colors: [
                  AppColors.purple,
                  AppColors.electricBlue,
                  Colors.white,
                  AppColors.electricBlue,
                  AppColors.purple,
                ],
                stops: [
                  0.0,
                  (t - 0.18).clamp(0.0, 1.0),
                  t,
                  (t + 0.18).clamp(0.0, 1.0),
                  1.0,
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.schedule, size: 12, color: Colors.white),
                const SizedBox(width: 4),
                Text(
                  widget.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Coming Soon row for a social task category (Facebook / YouTube /
/// Instagram / WhatsApp / Gmail): brand badge on the left, the brand
/// name, and an English "Coming Soon" pill (the owner's explicit
/// choice). Shown only while the admin has not published any task under
/// the category; once a task exists, it appears as a normal live task.
class SocialComingSoonRow extends StatelessWidget {
  final TaskCategory category;

  const SocialComingSoonRow({super.key, required this.category});

  void _showDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.85, end: 1),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: AlertDialog(
          backgroundColor: AppColors.navyCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandBadge(category: category, size: 54),
              const SizedBox(height: 12),
              Text('${category.labelBn} — Coming Soon!',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text(
                'এই ধরনের টাস্ক এখনো চালু হয়নি। চালু হলে নোটিফিকেশনে জানিয়ে দেওয়া হবে।',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('ঠিক আছে'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        onTap: () => _showDialog(context),
        child: Row(
          children: [
            BrandBadge(category: category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(category.labelBn,
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700)),
                  const Text('Coming Soon',
                      style:
                          TextStyle(color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            const ShimmerBadge(label: 'Coming Soon'),
          ],
        ),
      ),
    );
  }
}
