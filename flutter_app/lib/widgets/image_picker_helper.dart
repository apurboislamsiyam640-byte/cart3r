import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Gallery image picking + downscaling shared by the Feed composer and
/// the Admin link-card form (the banner form has its own older copy).
///
/// The picked photo is downscaled on-device to max width 1080 and
/// re-encoded as JPEG, stepping quality (then width) down until safely
/// under the server's 800 KB decoded cap — same approach as banners.
/// Returns the base64 JPEG, or null when the user cancelled the picker.
/// Throws a [FormatException] with a friendly Bengali message when the
/// picked file cannot be used.
class ImagePickerHelper {
  ImagePickerHelper._();

  static Future<String?> pickJpegBase64() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    final raw = await picked.readAsBytes();
    final processed = processImage(raw);
    if (processed == null) {
      throw const FormatException(
          'এই ছবিটি ব্যবহার করা যাচ্ছে না। অন্য একটি ছবি বেছে নিন।');
    }
    return processed;
  }

  /// Downscales to max width 1080 and re-encodes as JPEG, shrinking the
  /// quality (then the width) until safely under the server's 800 KB cap.
  /// Returns base64, or null when the bytes are not a decodable image.
  static String? processImage(Uint8List raw) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    var out = decoded;
    if (out.width > 1080) out = img.copyResize(out, width: 1080);
    for (final quality in [85, 70, 55, 40]) {
      final bytes = img.encodeJpg(out, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    // Still too large: shrink the width and try once more.
    final smaller = img.copyResize(out, width: 720);
    for (final quality in [70, 55, 40]) {
      final bytes = img.encodeJpg(smaller, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    return base64Encode(img.encodeJpg(smaller, quality: 30));
  }
}
