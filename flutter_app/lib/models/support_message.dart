import 'json_num.dart';

/// One message in the in-app support chat. The thread is a single flat
/// stream per user; [sender] is 'user' or 'admin'.
class SupportMessage {
  final String id;
  final String sender; // 'user' | 'admin'
  final String message;
  final DateTime? createdAt;

  const SupportMessage({
    required this.id,
    required this.sender,
    required this.message,
    this.createdAt,
  });

  bool get isFromUser => sender == 'user';
  bool get isFromAdmin => sender == 'admin';

  factory SupportMessage.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] ?? json['created_at'];
    return SupportMessage(
      id: json['id']?.toString() ?? '',
      sender: json['sender']?.toString() ?? 'user',
      message: json['message']?.toString() ?? '',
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
      userName: (json['userName'] ?? json['full_name'] ?? json['name'])
              ?.toString() ??
          '',
      userNo: toIntOrNull(json['userNo']) ??
          toIntOrNull(json['user_no']),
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
