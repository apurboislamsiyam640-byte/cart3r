import 'package:flutter/material.dart';

import '../models/task_model.dart';

/// Brand badge tiles for the social task categories (Facebook, YouTube,
/// Instagram, WhatsApp, Gmail), drawn with shapes and glyphs in each
/// brand's colours — no image assets needed. Shown at 44×44 in the task
/// list's Coming Soon rows.
class BrandBadge extends StatelessWidget {
  final TaskCategory category;
  final double size;

  const BrandBadge({super.key, required this.category, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.28);
    Widget tile({Color? color, Gradient? gradient, Widget? child}) =>
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            gradient: gradient,
            borderRadius: radius,
          ),
          alignment: Alignment.center,
          child: child,
        );

    switch (category) {
      case TaskCategory.facebook:
        return tile(
          color: const Color(0xFF1877F2),
          child: Text('f',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.62,
                  fontWeight: FontWeight.w900,
                  height: 1)),
        );
      case TaskCategory.youtube:
        return tile(
          color: const Color(0xFFFF0000),
          child: Icon(Icons.play_arrow, color: Colors.white, size: size * 0.58),
        );
      case TaskCategory.instagram:
        return tile(
          gradient: const LinearGradient(
            colors: [
              Color(0xFFFEDA75),
              Color(0xFFFA7E1E),
              Color(0xFFD62976),
              Color(0xFF962FBF),
              Color(0xFF4F5BD5),
            ],
            begin: Alignment.bottomLeft,
            end: Alignment.topRight,
          ),
          child: Icon(Icons.camera_alt_outlined,
              color: Colors.white, size: size * 0.52),
        );
      case TaskCategory.whatsapp:
        return Container(
          width: size,
          height: size,
          decoration:
              const BoxDecoration(color: Color(0xFF25D366), shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Icon(Icons.call, color: Colors.white, size: size * 0.5),
        );
      case TaskCategory.gmail:
        return tile(
          color: Colors.white,
          child: Text('M',
              style: TextStyle(
                  color: const Color(0xFFEA4335),
                  fontSize: size * 0.52,
                  fontWeight: FontWeight.w900,
                  height: 1)),
        );
      default:
        return tile(
          color: const Color(0xFF334155),
          child: Icon(Icons.task_alt, color: Colors.white, size: size * 0.5),
        );
    }
  }
}
