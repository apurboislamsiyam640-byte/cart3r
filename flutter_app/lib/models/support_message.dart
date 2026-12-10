import 'dart:convert';
import 'dart:typed_data';

import 'json_num.dart';

/// One message in the in-app support chat. The thread is a single flat
/// stream per user; [sender] is 'user' or 'admin'.
class SupportMessage {
  final String id;
  final String sender; // 'user' | 'admin'
  final String message;

  /// Base64 JPEG photo/screenshot attached to the message, if any.
  /// An image-only message has an empty [message].
  final String? imageData;

  /// Soft-deleted: server sends message/imageData as null and the thread
  /// renders a muted "This message was deleted" placeholder.
  final bool isDeleted;
  final DateTime? createdAt;

  const SupportMessage({
    required this.id,
    required this.sender,
    required this.message,
    this.imageData,
    this.isDeleted = false,
    this.createdAt,
  });

  bool get isFromUser => sender == 'user';
  bool get isFromAdmin => sender == 'admin';
  bool get hasImage => imageData != null && imageData!.isNotEmpty;

  Uint8List? get imageBytes {
    if (!hasImage) return null;
    try {
      return base64Decode(imageData!);
    } catch (_) {
      return null;
    }
  }

  factory SupportMessage.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] ?? json['created_at'];
    final image = (json['imageData'] ?? json['image_data'])?.toString();
    return SupportMessage(
      id: json['id']?.toString() ?? '',
      sender: json['sender']?.toString() ?? 'user',
      message: json['message']?.toString() ?? '',
      imageData: (image == null || image.isEmpty) ? null : image,
      isDeleted: json['isDeleted'] == true || json['is_deleted'] == true,
      createdAt: rawDate == null ? null : DateTime.tryParse(rawDate.toString()),
    );
  }
}

/// One row of the admin support inbox: the latest state of a user's
/// support conversation, with the unread (not-yet-seen-by-admin) count.
class SupportConversation {
  final String userId;
  final String userName;
  final int? userNo;
  final String lastMessage;
  final String lastSender; // 'user' | 'admin'
  final DateTime? lastMessageAt;
  final int unreadCount;

  const SupportConversation({
    required this.userId,
    required this.userName,
    this.userNo,
    required this.lastMessage,
    required this.lastSender,
    this.lastMessageAt,
    this.unreadCount = 0,
  });

  factory SupportConversation.fromJson(Map<String, dynamic> json) {
    final rawDate = json['lastMessageAt'] ?? json['last_message_at'];
    return SupportConversation(
      userId: (json['userId'] ?? json['user_id'])?.toString() ?? '',
      userName:
          (json['userName'] ?? json['full_name'] ?? json['name'])?.toString() ??
              '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      lastMessage:
          (json['lastMessage'] ?? json['last_message'])?.toString() ?? '',
      lastSender:
          (json['lastSender'] ?? json['last_sender'])?.toString() ?? 'user',
      lastMessageAt:
          rawDate == null ? null : DateTime.tryParse(rawDate.toString()),
      unreadCount: toIntOrNull(json['unreadCount']) ??
          toIntOrNull(json['unread_count']) ??
          0,
    );
  }
}

/// One row of the admin support messenger: EVERY registered user (new
/// registrations appear automatically), with their latest support
/// message state. Users who never messaged have null message fields.
class SupportUser {
  final String id;
  final String name;
  final int? userNo;
  final String whatsapp;
  final String gmail;
  final String? avatarData;
  final DateTime? createdAt;
  final DateTime? lastMessageAt;
  final String? lastMessagePreview;

  /// Last message carries a photo; with an empty preview the row shows
  /// a "Sent a photo" label instead.
  final bool lastMessageHasImage;
  final String? lastSender; // 'user' | 'admin' | null
  final int unreadCount;

  const SupportUser({
    required this.id,
    required this.name,
    this.userNo,
    this.whatsapp = '',
    this.gmail = '',
    this.avatarData,
    this.createdAt,
    this.lastMessageAt,
    this.lastMessagePreview,
    this.lastMessageHasImage = false,
    this.lastSender,
    this.unreadCount = 0,
  });

  /// Registered within the last 24 hours — shown with a "নতুন/New" badge.
  bool get isNew {
    final created = createdAt;
    if (created == null) return false;
    return DateTime.now().difference(created) < const Duration(hours: 24);
  }

  bool get hasMessaged => lastMessageAt != null;

  factory SupportUser.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic raw) =>
        raw == null ? null : DateTime.tryParse(raw.toString());
    final avatar = (json['avatarData'] ?? json['avatar_data'])?.toString();
    return SupportUser(
      id: json['id']?.toString() ?? '',
      name: (json['name'] ?? json['full_name'])?.toString() ?? '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      whatsapp: (json['whatsapp'] ?? json['whatsapp_number'])?.toString() ?? '',
      gmail: json['gmail']?.toString() ?? '',
      avatarData: (avatar == null || avatar.isEmpty) ? null : avatar,
      createdAt: parseDate(json['createdAt'] ?? json['created_at']),
      lastMessageAt:
          parseDate(json['lastMessageAt'] ?? json['last_message_at']),
      lastMessagePreview:
          (json['lastMessagePreview'] ?? json['last_message'])?.toString(),
      lastMessageHasImage: json['lastMessageHasImage'] == true ||
          json['last_message_has_image'] == true,
      lastSender: (json['lastSender'] ?? json['last_sender'])?.toString(),
      unreadCount: toIntOrNull(json['unreadCount']) ??
          toIntOrNull(json['unread_count']) ??
          0,
    );
  }
}
