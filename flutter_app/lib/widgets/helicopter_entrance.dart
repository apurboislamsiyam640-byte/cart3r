import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/welcome_voice.dart';
import '../theme/app_theme.dart';

/// Entrance animation (~4s, tap to skip, form usable immediately).
/// Uses Enumo's sample artwork frames (embedded assets) animated with
/// crossfade + scale/translate/parallax + glow effects, so it looks
/// exactly like the samples — not code-drawn:
/// 1. Helicopter flies in over the glowing H platform.
/// 2. Boy steps out of the helicopter holding the gift box.
/// 3. Helicopter flies away; boy puts the box down and opens it.
/// 4. Treasure glow, boy waves, "Data entry Homework" — form below.
/// Main + tail rotor blades visibly spin (blur disc + rotating blades)
/// aligned over the helicopter in every frame.
class HelicopterEntrance extends StatefulWidget {
  final double height;
  const HelicopterEntrance({super.key, this.height = 340});

  @override
  State<HelicopterEntrance> createState() => _HelicopterEntranceState();
}

class _HelicopterEntranceState extends State<HelicopterEntrance>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4000),
  )..forward();

  /// Rotor spin: 1s loop, keeps blades turning even on the final frame.
  late final AnimationController _rotor = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat();

  static const _frames = [
    'assets/images/entrance_1_flyin.jpg',
    'assets/images/entrance_2_boy_box.jpg',
    'assets/images/entrance_3_box_open.jpg',
    'assets/images/entrance_4_form.jpg',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final f in _frames) {
      precacheImage(AssetImage(f), context);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _rotor.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  double _ease(double x) => 1 - math.pow(1 - x, 3).toDouble();

  /// Opacity of frame [i]: fades in, holds, fades out as next arrives.
  double _opacity(double t, int i) {
    const starts = [0.0, 0.26, 0.52, 0.76];
    const ends = [0.34, 0.60, 0.84, 1.01];
    final fadeIn = i == 0 ? 1.0 : _ease(_seg(t, starts[i], starts[i] + 0.10));
    final fadeOut = i == 3 ? 1.0 : 1 - _ease(_seg(t, ends[i] - 0.10, ends[i]));
    return (fadeIn * fadeOut).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        _c.forward(from: 1);
        WelcomeVoice.instance.stop();
      },
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _rotor]),
          builder: (context, _) {
            final t = _c.value;
            final frames = <_FrameState>[
              for (var i = 0; i < _frames.length; i++)
                (
                  opacity: _opacity(t, i),
                  // Zoomed slightly out + top-pinned so the main rotor
                  // hub/blades and the title stay inside the frame.
                  scale: const [0.885, 0.82, 0.885, 0.80][i] +
                      0.02 * _seg(t, i * 0.25, i * 0.25 + 0.35),
                  dx: i == 0 ? -46 * (1 - _ease(_seg(t, 0, 0.30))) : 0.0,
                  dy: i == 0
                      ? -18 * (1 - _ease(_seg(t, 0, 0.30)))
                      : math.sin(t * math.pi * 6 + i) * 2,
                ),
            ];
            return ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0, -0.4),
                        radius: 1.1,
                        colors: [Color(0xFF2A1060), Color(0xFF050A1F)],
                      ),
                    ),
                  ),
                  for (var i = 0; i < _frames.length; i++)
                    if (frames[i].opacity > 0)
                      Opacity(
                        opacity: frames[i].opacity,
                        child: Transform.translate(
                          offset: Offset(frames[i].dx, frames[i].dy),
                          child: Transform.scale(
                            scale: frames[i].scale,
                            alignment: Alignment.topCenter,
                            // Full-height artwork (not pre-clipped by cover)
                            // so rotor + title both survive the scale-down.
                            child: LayoutBuilder(
                              builder: (context, box) => OverflowBox(
                                maxHeight: box.maxWidth * 877 / 780,
                                alignment: Alignment.topCenter,
                                child: SizedBox(
                                  width: box.maxWidth,
                                  height: box.maxWidth * 877 / 780,
                                  child:
                                      Image.asset(_frames[i], fit: BoxFit.fill),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  CustomPaint(painter: _GlowPainter(t, _rotor.value, frames)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x55050A1F)],
                        stops: [0.78, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

typedef _FrameState = ({double opacity, double scale, double dx, double dy});

/// Spinning rotors, platform/box glow and rising sparkles over the artwork.
class _GlowPainter extends CustomPainter {
  final double t;

  /// 0..1 rotor loop (1s); main rotor does 6 revolutions per loop.
  final double rotorT;
  final List<_FrameState> frames;
  _GlowPainter(this.t, this.rotorT, this.frames);

  // Rotor geometry per frame, in source-image fractions (780x877 assets):
  // main hub centre, main disc width, tail hub centre, tail radius.
  static const _rotors = [
    (
      hub: Offset(0.360, 0.085),
      disc: 0.64,
      tail: Offset(0.115, 0.160),
      tailR: 0.040,
      ih: 877.0
    ),
    (
      hub: Offset(0.365, 0.105),
      disc: 0.66,
      tail: Offset(0.125, 0.225),
      tailR: 0.042,
      ih: 877.0
    ),
    (
      hub: Offset(0.715, 0.065),
      disc: 0.32,
      tail: Offset(0.615, 0.115),
      tailR: 0.022,
      ih: 877.0
    ),
    (
      hub: Offset(0.360, 0.085),
      disc: 0.64,
      tail: Offset(0.115, 0.160),
      tailR: 0.040,
      ih: 877.0
    ),
  ];

  /// Map a source-image fraction point to widget coordinates, following
  /// BoxFit.cover plus the frame's translate/scale (about centre).
  Offset _map(Size size, _FrameState f, Offset frac, double ih) {
    const iw = 780.0;
    final s = math.max(size.width / iw, size.height / ih);
    final dw = iw * s * f.scale, dh = ih * s * f.scale;
    // Cover + topCenter alignment, scaled about top-centre.
    final x = (size.width - dw) / 2 + frac.dx * dw + f.dx;
    final y = frac.dy * dh + f.dy;
    return Offset(x, y);
  }

  double _imgW(Size size, _FrameState f, double ih) =>
      780 * math.max(size.width / 780, size.height / ih) * f.scale;

  void _mainRotor(Canvas canvas, Offset c, double discW, double alpha) {
    final rx = discW / 2, ry = rx * 0.17;
    final angle = rotorT * math.pi * 12; // 6 rev/s
    // Motion-blur disc.
    canvas.drawOval(
      Rect.fromCenter(center: c, width: discW, height: ry * 2),
      Paint()
        ..shader = RadialGradient(colors: [
          Colors.white.withOpacity(0.16 * alpha),
          const Color(0xFFB388FF).withOpacity(0.10 * alpha),
          Colors.white.withOpacity(0.0),
        ], stops: const [
          0.55,
          0.85,
          1.0
        ]).createShader(
            Rect.fromCenter(center: c, width: discW, height: ry * 2)),
    );
    // Rim streaks.
    for (final (scaleR, a) in [(1.0, 0.35), (0.82, 0.22)]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: c, width: discW * scaleR, height: ry * 2 * scaleR),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white.withOpacity(a * alpha)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }
    // Blades: 3, with two fading ghost trails behind each.
    for (var b = 0; b < 3; b++) {
      for (var g = 2; g >= 0; g--) {
        final a = angle + b * 2 * math.pi / 3 - g * 0.38;
        final tip = Offset(c.dx + math.cos(a) * rx, c.dy + math.sin(a) * ry);
        final strength = [1.0, 0.45, 0.20][g];
        canvas.drawLine(
          c,
          tip,
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(2.2, discW * 0.016) * (g == 0 ? 1 : 1.5)
            ..shader = LinearGradient(colors: [
              Colors.white.withOpacity(0.25 * strength * alpha),
              Colors.white.withOpacity(0.95 * strength * alpha),
              const Color(0xFFD1B3FF).withOpacity(0.85 * strength * alpha),
            ]).createShader(Rect.fromPoints(c, tip))
            ..maskFilter =
                MaskFilter.blur(BlurStyle.normal, g == 0 ? 0.6 : 2.2),
        );
      }
    }
    // Hub cap.
    canvas.drawCircle(c, math.max(3.0, discW * 0.022),
        Paint()..color = const Color(0xFF7C4DFF).withOpacity(alpha));
    canvas.drawCircle(c, math.max(1.6, discW * 0.011),
        Paint()..color = Colors.white.withOpacity(0.9 * alpha));
  }

  void _tailRotor(Canvas canvas, Offset c, double r, double alpha) {
    final angle = -rotorT * math.pi * 24; // 12 rev/s, opposite sense
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white.withOpacity(0.10 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    for (var b = 0; b < 3; b++) {
      for (var g = 1; g >= 0; g--) {
        final a = angle + b * 2 * math.pi / 3 + g * 0.5;
        final tip = Offset(c.dx + math.cos(a) * r, c.dy + math.sin(a) * r);
        canvas.drawLine(
          c,
          tip,
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = math.max(1.6, r * 0.16)
            ..color = Colors.white.withOpacity((g == 0 ? 0.75 : 0.30) * alpha)
            ..maskFilter =
                MaskFilter.blur(BlurStyle.normal, g == 0 ? 0.5 : 1.6),
        );
      }
    }
    canvas.drawCircle(c, math.max(1.4, r * 0.14),
        Paint()..color = Colors.white.withOpacity(0.9 * alpha));
  }

  double _seg(double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;

    // Spinning main + tail rotors, aligned per frame, fading with crossfade.
    for (var i = 0; i < frames.length; i++) {
      final f = frames[i];
      if (f.opacity <= 0.01) continue;
      final r = _rotors[i];
      final imgW = _imgW(size, f, r.ih);
      _mainRotor(canvas, _map(size, f, r.hub, r.ih), r.disc * imgW, f.opacity);
      _tailRotor(
          canvas, _map(size, f, r.tail, r.ih), r.tailR * imgW, f.opacity);
    }

    // Platform glow pulse.
    final pulse = 0.5 + 0.5 * math.sin(t * math.pi * 6);
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(w * 0.38, h * 0.56),
          width: w * (0.60 + pulse * 0.05),
          height: h * 0.13),
      Paint()
        ..color = AppColors.cyan.withOpacity(0.10 + 0.07 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // Box glow + sparkles grow as the box opens (frames 3-4).
    final boxP = _seg(0.52, 0.90);
    if (boxP > 0) {
      final c = Offset(w * 0.78, h * 0.60);
      canvas.drawCircle(
        c,
        w * 0.20 * boxP,
        Paint()
          ..color = AppColors.gold.withOpacity(0.22 * boxP)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
      );
      for (var i = 0; i < 12; i++) {
        final ang = -math.pi / 2 + (i - 5.5) * 0.28;
        final d = h * (0.10 + boxP * 0.24) * (0.7 + (i % 3) * 0.2);
        _sparkle(
          canvas,
          Offset(c.dx + math.cos(ang) * d, c.dy + math.sin(ang) * d),
          4 + (i % 3) * 2.4,
          AppColors.gold.withOpacity(boxP),
        );
      }
      for (var i = 0; i < 6; i++) {
        final rise = (t * 1.3 + i * 0.17) % 1.0;
        canvas.drawCircle(
          Offset(w * (0.68 + i * 0.05), h * (0.66 - rise * 0.34)),
          3.4,
          Paint()..color = AppColors.gold.withOpacity(boxP * (1 - rise)),
        );
      }
    }
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _GlowPainter old) =>
      old.t != t || old.rotorT != rotorT;
}
