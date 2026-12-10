import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Round user avatar: the profile photo (base64 JPEG from the server)
/// when there is one, otherwise the name's first letter on a themed
/// circle. Used by the Feed, comments and the support messenger list.
class UserAvatar extends StatelessWidget {
  final String name;
  final String? avatarData;
  final double radius;

  const UserAvatar({
    super.key,
    required this.name,
    this.avatarData,
    this.radius = 20,
  });

  Uint8List? get _bytes {
    final data = avatarData;
    if (data == null || data.isEmpty) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final trimmed = name.trim();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.purple.withOpacity(0.25),
      backgroundImage: bytes == null ? null : MemoryImage(bytes),
      child: bytes == null
          ? Text(
              trimmed.isNotEmpty ? trimmed[0].toUpperCase() : 'U',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.8,
              ),
            )
          : null,
    );
  }
}
