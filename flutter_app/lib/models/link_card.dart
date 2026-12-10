import 'dart:convert';
import 'dart:typed_data';

import 'json_num.dart';

/// One dashboard link card: the owner adds a title + optional image +
/// link from the Admin Panel; it shows on Home with a Start button that
/// opens the link externally. On/off per card, no app update needed.
class LinkCard {
  final String id;
  final String title;

  /// Base64 JPEG stored in the database like banner images; null = none.
  final String? imageData;
  final String url;
  final bool isActive;
  final int sortOrder;
  final DateTime? createdAt;

  const LinkCard({
    required this.id,
    required this.title,
    this.imageData,
    required this.url,
    this.isActive = true,
    this.sortOrder = 0,
    this.createdAt,
  });

  bool get hasImage => imageData != null && imageData!.isNotEmpty;

  /// Decoded image bytes for Image.memory; null when missing/corrupt.
  Uint8List? get imageBytes {
    if (!hasImage) return null;
    try {
      return base64Decode(imageData!);
    } catch (_) {
      return null;
    }
  }

  factory LinkCard.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] ?? json['created_at'];
    final image = (json['imageData'] ?? json['image_data'])?.toString();
    return LinkCard(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      imageData: (image == null || image.isEmpty) ? null : image,
      url: json['url']?.toString() ?? '',
      // The user-side list only carries active cards, so an absent flag
      // means active; the admin list sends it explicitly.
      isActive: json['isActive'] != false && json['is_active'] != false,
      sortOrder: toIntOrNull(json['sortOrder']) ??
          toIntOrNull(json['sort_order']) ??
          0,
      createdAt: rawDate == null ? null : DateTime.tryParse(rawDate.toString()),
    );
  }
}
