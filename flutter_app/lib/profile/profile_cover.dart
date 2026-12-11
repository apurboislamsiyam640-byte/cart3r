import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Profile cover photo (base64 JPEG from the server) with the themed
/// gradient + Crown-C watermark as the fallback when the user has not
/// set a cover — or when the stored bytes cannot be decoded. Shared by
/// the public profile page, My Profile and the Edit Profile preview so
/// the header looks identical everywhere.
class ProfileCover extends StatelessWidget {
  final String? coverData;
  final double height;
  final BorderRadius borderRadius;

  const ProfileCover({
    super.key,
    required this.coverData,
    this.height = 190,
    this.borderRadius =
        const BorderRadius.vertical(bottom: Radius.circular(24)),
  });

  Uint8List? get _bytes {
    final data = coverData;
    if (data == null || data.isEmpty) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  Widget _fallback() {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
            decoration: BoxDecoration(gradient: AppColors.balanceGradient)),
        // Soft neon glows, echoing GradientScaffold.
        Positioned(
          top: -70,
          right: -40,
          child: Container(
            width: 190,
            height: 190,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                AppColors.purpleBright.withOpacity(0.45),
                AppColors.purpleBright.withOpacity(0),
              ]),
            ),
          ),
        ),
        Positioned(
          bottom: -80,
          left: -50,
          child: Container(
            width: 200,
            height: 200,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [
                AppColors.blue.withOpacity(0.40),
                AppColors.blue.withOpacity(0),
              ]),
            ),
          ),
        ),
        const Positioned(
          right: 22,
          top: 18,
          child: Opacity(opacity: 0.35, child: CrownCMark(size: 64)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: bytes == null
            ? _fallback()
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(),
              ),
      ),
    );
  }
}
