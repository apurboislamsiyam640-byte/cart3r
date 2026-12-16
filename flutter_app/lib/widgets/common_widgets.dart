import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Full-screen scaffold with the CART3R navy gradient background and the
/// soft blue/purple neon glows seen in the design samples.
class GradientScaffold extends StatelessWidget {
  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;

  const GradientScaffold({
    super.key,
    required this.body,
    this.appBar,
    this.bottomNavigationBar,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    // AnimatedContainer so a design (theme) switch cross-fades the whole
    // background over ~600ms instead of snapping to the new colors.
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(gradient: AppColors.backgroundGradient),
      child: Stack(
        children: [
          // Neon glow accents (pure decoration, like the sample artwork).
          Positioned(
            top: -110,
            right: -70,
            child: _Glow(color: AppColors.purpleBright, size: 260),
          ),
          Positioned(
            bottom: -130,
            left: -90,
            child: _Glow(color: AppColors.blue, size: 300),
          ),
          Scaffold(
            backgroundColor: Colors.transparent,
            appBar: appBar,
            body: body,
            bottomNavigationBar: bottomNavigationBar,
            floatingActionButton: floatingActionButton,
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final Color color;
  final double size;
  const _Glow({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color.withOpacity(0.20), color.withOpacity(0)],
          ),
        ),
      ),
    );
  }
}

/// Glassmorphism-style card: translucent fill, soft border, subtle shadow.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Gradient? gradient;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
    this.borderColor,
    this.radius = 20,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: gradient,
        color: gradient == null ? Colors.white.withOpacity(0.06) : null,
        borderRadius: BorderRadius.circular(radius),
        border:
            Border.all(color: borderColor ?? Colors.white.withOpacity(0.13)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.32),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) return card;
    return _PressScale(
      onTap: onTap!,
      borderRadius: BorderRadius.circular(radius),
      child: card,
    );
  }
}

/// Rounded gradient icon tile used on cards and list rows in the samples.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;

  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 48,
    this.iconSize = 24,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withOpacity(0.95), color.withOpacity(0.45)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(color: color.withOpacity(0.65)),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
  }
}

/// Section title row, e.g. "Quick Actions ......... See All >".
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 4,
          height: subtitle == null ? 20 : 34,
          decoration: BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(999),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      height: 1.25)),
              if (subtitle != null)
                Text(subtitle!,
                    style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                        height: 1.35)),
            ],
          ),
        ),
        if (actionLabel != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!,
                      style: TextStyle(
                          color: AppColors.electricBlue,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                  Icon(Icons.chevron_right,
                      size: 16, color: AppColors.electricBlue),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Primary call-to-action button with the theme's neon gradient.
/// Scales down slightly (0.97) while pressed, so every main button in
/// the app gets the same tactile press feedback from this one place.
class GradientButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  });

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed;
    final loading = widget.loading;
    // A Listener (not a gesture recognizer) observes the touch without
    // competing with the ElevatedButton's own tap handling.
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && onPressed != null && !loading ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: onPressed == null ? null : AppColors.primaryGradient,
              color: onPressed == null ? Colors.white.withOpacity(0.12) : null,
              borderRadius: BorderRadius.circular(16),
              boxShadow: onPressed == null
                  ? null
                  : [
                      BoxShadow(
                        color: AppColors.purple.withOpacity(0.45),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
            ),
            child: ElevatedButton(
              onPressed: loading ? null : onPressed,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: Colors.white),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(widget.label,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w700)),
                        if (widget.icon != null) ...[
                          const SizedBox(width: 8),
                          Icon(widget.icon, size: 19),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app-name wordmark: white "Data entry" followed by a blue→purple
/// gradient "Homework" (mirroring the old brand styling). Set [twoLines]
/// for the big centered logo lockup so the longer name stacks nicely;
/// otherwise it renders on one line and callers wrap it in a FittedBox
/// to scale down in narrow headers.
class Cart3rWordmark extends StatelessWidget {
  final double fontSize;
  final bool twoLines;
  const Cart3rWordmark({super.key, this.fontSize = 30, this.twoLines = false});

  @override
  Widget build(BuildContext context) {
    return RichText(
      textAlign: twoLines ? TextAlign.center : TextAlign.start,
      text: TextSpan(
        style: TextStyle(
          fontFamily: 'Roboto',
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
        children: [
          TextSpan(
              text: twoLines ? 'Data entry\n' : 'Data entry ',
              style: const TextStyle(color: Colors.white)),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: ShaderMask(
              shaderCallback: (rect) =>
                  AppColors.primaryGradient.createShader(rect),
              child: Text(
                'Homework',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: fontSize,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gold crown above a big gradient "C" — the brand mark from the samples,
/// drawn purely with widgets/text (no external image).
class CrownCMark extends StatelessWidget {
  final double size;
  const CrownCMark({super.key, this.size = 84});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: -size * 0.16,
            left: size * 0.02,
            child: Transform.rotate(
              angle: -0.18,
              child: Icon(Icons.workspace_premium,
                  color: AppColors.gold, size: size * 0.34),
            ),
          ),
          ShaderMask(
            shaderCallback: (rect) =>
                AppColors.primaryGradient.createShader(rect),
            child: Text(
              'C',
              style: TextStyle(
                fontSize: size * 0.88,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1,
                shadows: [
                  Shadow(
                      color: AppColors.purple.withOpacity(0.6), blurRadius: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full logo lockup (mark + wordmark + tagline), used on the splash screen.
class Cart3rLogo extends StatelessWidget {
  final double size;
  final bool showWordmark;

  const Cart3rLogo({super.key, this.size = 84, this.showWordmark = true});

  @override
  Widget build(BuildContext context) {
    if (!showWordmark) return CrownCMark(size: size);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CrownCMark(size: size),
        SizedBox(height: size * 0.10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Cart3rWordmark(fontSize: size * 0.36, twoLines: true),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'DATA ENTRY & EARNING APP',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.4,
          ),
        ),
      ],
    );
  }
}

/// Compact horizontal brand for screen headers (Home / Admin), matching the
/// samples: small crown-C mark followed by the app-name wordmark. The
/// wordmark scales down to fit the width left over by the other header
/// actions, so the longer name never overflows.
class Cart3rBrand extends StatelessWidget {
  final double markSize;
  final double fontSize;
  final String? subtitle;

  const Cart3rBrand({
    super.key,
    this.markSize = 34,
    this.fontSize = 19,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CrownCMark(size: markSize),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Cart3rWordmark(fontSize: fontSize),
              ),
              if (subtitle != null)
                Text(subtitle!,
                    style: TextStyle(
                        color: AppColors.electricBlue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Small pill used for statuses (Pending / Approved / Paid ...).
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  const StatusPill({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
          ),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_outline : Icons.check_circle_outline,
              color: error ? Colors.white : AppColors.green, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(height: 1.4))),
        ],
      ),
      backgroundColor: error ? AppColors.danger : AppColors.navyCard,
      duration: Duration(seconds: error ? 4 : 3),
    ),
  );
}

/// Friendly empty / error state with an optional retry button.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  final VoidCallback? onRetry;

  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withOpacity(0.06),
                border: Border.all(color: Colors.white.withOpacity(0.13)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.purple.withOpacity(0.25),
                    blurRadius: 22,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Icon(icon, size: 38, color: AppColors.textMuted),
            ),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.textMuted, fontSize: 14.5, height: 1.5)),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('আবার চেষ্টা করুন')),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tactile press feedback: scales to 0.97 while pressed, springs back.
/// Transform-only, so text stays sharp and readable.
class _PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final BorderRadius borderRadius;
  const _PressScale(
      {required this.child, required this.onTap, required this.borderRadius});

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
