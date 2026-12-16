import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/welcome_voice.dart';
import '../theme/app_theme.dart';

/// Entrance animation: a helicopter flies in from the side, a boy
/// character lands, and a box opens revealing the form below.
/// Pure Flutter drawing (no assets), ~1.4s, tap to skip, and it never
/// blocks the form — the form is usable from the first frame.
class HelicopterEntrance extends StatefulWidget {
  final double height;
  const HelicopterEntrance({super.key, this.height = 150});

  @override
  State<HelicopterEntrance> createState() => _HelicopterEntranceState();
}

class _HelicopterEntranceState extends State<HelicopterEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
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
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _EntrancePainter(_c.value),
          ),
        ),
      ),
    );
  }
}

class _EntrancePainter extends CustomPainter {
  final double t; // 0..1
  _EntrancePainter(this.t);

  double _seg(double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  double _ease(double x) => 1 - math.pow(1 - x, 3).toDouble();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final groundY = h * 0.92;

    // Ground glow line
    canvas.drawLine(
      Offset(w * 0.08, groundY),
      Offset(w * 0.92, groundY),
      Paint()
        ..color = AppColors.electricBlue.withOpacity(0.35)
        ..strokeWidth = 2,
    );

    // Box (center): lid opens in last segment, light bursts out.
    final boxP = _ease(_seg(0.65, 1.0));
    final boxW = w * 0.30, boxH = h * 0.30;
    final boxX = w / 2 - boxW / 2, boxY = groundY - boxH;
    if (boxP > 0) {
      final glow = Paint()
        ..color = AppColors.gold.withOpacity(0.35 * boxP)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      canvas.drawCircle(Offset(w / 2, boxY), boxW * 0.7 * boxP, glow);
    }
    final boxPaint = Paint()..color = AppColors.purple;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(boxX, boxY, boxW, boxH), const Radius.circular(8)),
      boxPaint,
    );
    // Lid rotates open
    canvas.save();
    canvas.translate(boxX, boxY);
    canvas.rotate(-boxP * 1.9);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(0, -boxH * 0.22, boxW, boxH * 0.22),
          const Radius.circular(6)),
      Paint()..color = AppColors.electricBlue,
    );
    canvas.restore();
    // Star sparkles from box
    if (boxP > 0.2) {
      final sp = Paint()..color = AppColors.gold;
      for (var i = 0; i < 5; i++) {
        final ang = -math.pi / 2 + (i - 2) * 0.45;
        final d = boxH * 1.1 * boxP;
        canvas.drawCircle(
            Offset(w / 2 + math.cos(ang) * d, boxY + math.sin(ang) * d),
            3,
            sp);
      }
    }

    // Boy: drops from helicopter to beside the box, then waves.
    final boyP = _ease(_seg(0.30, 0.55));
    if (boyP > 0) {
      // Steps out of landed helicopter, walks to the box.
      final bx = w * 0.62 + (w * 0.70 - w * 0.62) * _ease(_seg(0.5, 0.7));
      final by = (h * 0.62) + (groundY - h * 0.62) * boyP;
      _drawBoy(canvas, Offset(bx, by), h, wave: _seg(0.85, 1.0));
    }

    // Helicopter: flies in from left, hovers, exits right at the end.
    final inP = _ease(_seg(0.0, 0.35));
    final landP = _ease(_seg(0.25, 0.45));
    final outP = _ease(_seg(0.52, 0.78));
    final hx = (-w * 0.25) + (w * 0.62 + w * 0.25) * inP + w * 0.75 * outP;
    final hy = h * 0.24 +
        (h * 0.52 - h * 0.24) * landP * (1 - outP) +
        math.sin(t * math.pi * 6) * 2 * (1 - landP);
    _drawHelicopter(canvas, Offset(hx, hy), w * 0.34, t);
  }

  void _drawHelicopter(Canvas canvas, Offset c, double w, double t) {
    final body = Paint()..color = AppColors.electricBlue;
    final dark = Paint()..color = AppColors.navyCard;
    // Tail
    canvas.drawRect(
        Rect.fromLTWH(c.dx - w * 0.55, c.dy - w * 0.05, w * 0.35, w * 0.09),
        body);
    canvas.drawRect(
        Rect.fromLTWH(c.dx - w * 0.60, c.dy - w * 0.18, w * 0.07, w * 0.26),
        body);
    // Body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: w * 0.62, height: w * 0.34),
          Radius.circular(w * 0.17)),
      body,
    );
    // Cockpit window
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(c.dx + w * 0.08, c.dy - w * 0.13, w * 0.20, w * 0.20),
          Radius.circular(w * 0.08)),
      Paint()..color = Colors.white.withOpacity(0.85),
    );
    // Skids
    final skid = Paint()
      ..color = Colors.white70
      ..strokeWidth = 3;
    canvas.drawLine(Offset(c.dx - w * 0.25, c.dy + w * 0.28),
        Offset(c.dx + w * 0.30, c.dy + w * 0.28), skid);
    canvas.drawLine(Offset(c.dx - w * 0.12, c.dy + w * 0.16),
        Offset(c.dx - w * 0.18, c.dy + w * 0.28), skid);
    canvas.drawLine(Offset(c.dx + w * 0.18, c.dy + w * 0.16),
        Offset(c.dx + w * 0.24, c.dy + w * 0.28), skid);
    // Rotor mast + spinning blades (scaleX oscillation)
    canvas.drawRect(
        Rect.fromLTWH(c.dx - 2, c.dy - w * 0.26, 4, w * 0.10), dark);
    final blade = (math.cos(t * math.pi * 24).abs() * 0.85 + 0.15) * w * 0.55;
    canvas.drawLine(Offset(c.dx - blade, c.dy - w * 0.27),
        Offset(c.dx + blade, c.dy - w * 0.27),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
    // Tail rotor
    canvas.drawCircle(Offset(c.dx - w * 0.565, c.dy - w * 0.05), w * 0.05,
        Paint()..color = Colors.white70);
  }

  void _drawBoy(Canvas canvas, Offset feet, double h, {double wave = 0}) {
    final s = h * 0.42; // boy height
    final skin = Paint()..color = const Color(0xFFF2C09A);
    final shirt = Paint()..color = AppColors.green;
    final pants = Paint()..color = AppColors.purple;
    final headC = Offset(feet.dx, feet.dy - s * 0.88);
    // Legs
    canvas.drawRect(
        Rect.fromLTWH(feet.dx - s * 0.13, feet.dy - s * 0.42, s * 0.10,
            s * 0.42),
        pants);
    canvas.drawRect(
        Rect.fromLTWH(
            feet.dx + s * 0.03, feet.dy - s * 0.42, s * 0.10, s * 0.42),
        pants);
    // Body
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(
              feet.dx - s * 0.17, feet.dy - s * 0.74, s * 0.34, s * 0.36),
          Radius.circular(s * 0.08)),
      shirt,
    );
    // Arms (right arm waves up)
    final arm = Paint()
      ..color = skin.color
      ..strokeWidth = s * 0.09
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(feet.dx - s * 0.17, feet.dy - s * 0.68),
        Offset(feet.dx - s * 0.30, feet.dy - s * 0.42), arm);
    final waveAng = -0.6 - wave * 0.9 + math.sin(wave * math.pi * 4) * 0.25;
    canvas.drawLine(
      Offset(feet.dx + s * 0.17, feet.dy - s * 0.68),
      Offset(feet.dx + s * 0.17 + math.cos(waveAng) * s * 0.30,
          feet.dy - s * 0.68 + math.sin(waveAng) * s * 0.30),
      arm,
    );
    // Head + hair + smile
    canvas.drawCircle(headC, s * 0.16, skin);
    canvas.drawArc(
      Rect.fromCircle(center: headC, radius: s * 0.165),
      math.pi * 1.05,
      math.pi * 0.9,
      false,
      Paint()
        ..color = const Color(0xFF2B2118)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.09,
    );
    final eye = Paint()..color = const Color(0xFF2B2118);
    canvas.drawCircle(
        Offset(headC.dx - s * 0.055, headC.dy - s * 0.01), s * 0.018, eye);
    canvas.drawCircle(
        Offset(headC.dx + s * 0.055, headC.dy - s * 0.01), s * 0.018, eye);
    canvas.drawArc(
      Rect.fromCircle(
          center: Offset(headC.dx, headC.dy + s * 0.03), radius: s * 0.07),
      0.15 * math.pi,
      0.7 * math.pi,
      false,
      Paint()
        ..color = const Color(0xFF2B2118)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _EntrancePainter old) => old.t != t;
}
