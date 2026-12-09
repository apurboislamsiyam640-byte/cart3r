import 'dart:convert';
import 'dart:typed_data';

/// One sliding banner / notice shown in the Home dashboard carousel.
///
/// Created by the admin from the Admin Panel: an image, a notice text, a
/// link and an optional button label. [expiresAt] is when the banner stops
/// showing on its own (null = stays until the admin deletes/hides it); the
/// server already filters expired/inactive banners out of the user list,
/// so [expired]/[isActive] only matter for the admin list.
class BannerItem {
  final String id;

  /// Base64 JPEG, stored in the database like profile photos.
  final String imageData;
  final String text;
  final String linkUrl;

  /// Button label for the detail view (server falls back to 'খুলুন').
  final String buttonText;
  final DateTime? expiresAt;
  final bool isActive;
  final bool expired;

  const BannerItem({
    required this.id,
    required this.imageData,
    required this.text,
    required this.linkUrl,
    required this.buttonText,
    this.expiresAt,
    this.isActive = true,
    this.expired = false,
  });

  /// Decoded image bytes for Image.memory; null when the data is missing
  /// or corrupt (callers show a placeholder in that case).
  Uint8List? get imageBytes {
    if (imageData.isEmpty) return null;
    try {
      return base64Decode(imageData);
    } catch (_) {
      return null;
    }
  }

  factory BannerItem.fromJson(Map<String, dynamic> json) {
    final rawExpiry = json['expiresAt'] ?? json['expires_at'];
    return BannerItem(
      id: json['id']?.toString() ?? '',
      imageData: (json['imageData'] ?? json['image_data'])?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      linkUrl: (json['linkUrl'] ?? json['link_url'])?.toString() ?? '',
      buttonText: (json['buttonText'] ?? json['button_text'])?.toString() ??
          'খুলুন',
      expiresAt:
          rawExpiry == null ? null : DateTime.tryParse(rawExpiry.toString()),
      // The user-side list omits these flags (server pre-filters), so an
      // absent value means active; the admin list sends them explicitly.
      isActive: json['isActive'] != false && json['is_active'] != false,
      expired: json['expired'] == true,
    );
  }
}
