import 'dart:convert';
import 'dart:typed_data';

import '../l10n/app_strings.dart';
import '../models/json_num.dart';
import '../services/api_service.dart';

/// Typed wrappers for user-to-user direct messages (DM), v1.3.0.
///
/// Contract (backend is the source of truth for blocking; a blocked
/// create/send/call answers 403):
///   GET    /dm/conversations                    -> {conversations:[...]}
///   GET    /dm/users?q=                         -> {users:[...]}
///   POST   /dm/conversations {userId}           -> {conversation:{...}}
///   GET    /dm/conversations/:id/messages       -> {messages, other, ...}
///          (fetching marks the thread read)
///   POST   /dm/conversations/:id/messages {text, imageData} -> {message}
///   DELETE /dm/messages/:id                     (own message, soft delete)
///   POST   /dm/block {userId}   POST /dm/unblock {userId}
///   GET    /dm/friends -> {friends, incoming, outgoing}
///   POST   /dm/friends/request {userId}
///   POST   /dm/friends/:id/accept | /reject   (reject also cancels
///          my own outgoing request)
///   POST   /dm/friends/remove {userId}
///   GET    /dm/blocked                          -> {users:[...]}
///   GET    /admin/dm/conversations
///   GET    /admin/dm/conversations/:id/messages
///   DELETE /admin/dm/conversations/:id
///
/// Privacy: the DM payloads carry only id / name / userNo / avatarData.
/// WhatsApp numbers and Gmail addresses are never part of this feature
/// and are never parsed or shown here, even if a payload contained them.
///
/// All parsing is defensive (ids may arrive as int, BIGINT string, or
/// UUID string; counts may be numeric strings) — see json_num.dart.

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

bool _bool(Object? v) => v == true || v == 'true' || v == 1;

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

Map<String, dynamic>? _map(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : null;

List<Map<String, dynamic>> _mapList(Object? v) => v is List
    ? v.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
    : const [];

/// The other person in a DM (or a search / blocked-list row).
/// Deliberately has NO whatsapp/gmail fields.
class DmUser {
  final String id;
  final String name;
  final int? userNo;
  final String? avatarData;

  const DmUser({
    required this.id,
    required this.name,
    this.userNo,
    this.avatarData,
  });

  factory DmUser.fromJson(Map<String, dynamic> json) {
    final avatar = _str(json['avatarData'] ?? json['avatar_data']);
    return DmUser(
      id: _str(json['id'] ?? json['userId'] ?? json['user_id']) ?? '',
      name: _str(json['name'] ?? json['full_name']) ?? '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      avatarData: avatar,
    );
  }
}

/// Preview of a conversation's latest message (list rows).
class DmLastMessage {
  final String text;
  final bool hasImage;
  final String senderId;
  final bool isDeleted;
  final DateTime? createdAt;

  const DmLastMessage({
    this.text = '',
    this.hasImage = false,
    this.senderId = '',
    this.isDeleted = false,
    this.createdAt,
  });

  factory DmLastMessage.fromJson(Map<String, dynamic> json) => DmLastMessage(
        text: _str(json['text'] ?? json['message']) ?? '',
        hasImage: _bool(json['hasImage'] ?? json['has_image']) ||
            _str(json['imageData'] ?? json['image_data']) != null,
        senderId: _str(json['senderId'] ?? json['sender_id']) ?? '',
        isDeleted: _bool(json['isDeleted'] ?? json['is_deleted']),
        createdAt: _date(json['createdAt'] ?? json['created_at']),
      );
}

/// One conversation row (GET /dm/conversations) or the create answer.
class DmConversation {
  final String id;
  final DmUser other;
  final DmLastMessage? lastMessage;
  final int unread;
  final bool blockedByMe;
  final bool blockedMe;
  final DateTime? updatedAt;

  const DmConversation({
    required this.id,
    required this.other,
    this.lastMessage,
    this.unread = 0,
    this.blockedByMe = false,
    this.blockedMe = false,
    this.updatedAt,
  });

  bool get isBlocked => blockedByMe || blockedMe;

  factory DmConversation.fromJson(Map<String, dynamic> json) {
    final other = _map(json['other'] ?? json['user'] ?? json['peer']);
    final last = _map(json['lastMessage'] ?? json['last_message']);
    return DmConversation(
      id: _str(json['id'] ?? json['conversationId']) ?? '',
      other: other == null
          ? const DmUser(id: '', name: '')
          : DmUser.fromJson(other),
      lastMessage: last == null ? null : DmLastMessage.fromJson(last),
      unread: toIntOrNull(json['unread']) ??
          toIntOrNull(json['unreadCount']) ??
          toIntOrNull(json['unread_count']) ??
          0,
      blockedByMe: _bool(json['blockedByMe'] ?? json['blocked_by_me']),
      blockedMe: _bool(json['blockedMe'] ?? json['blocked_me']),
      updatedAt: _date(json['updatedAt'] ??
          json['updated_at'] ??
          json['lastActivityAt'] ??
          json['last_message_at']),
    );
  }
}

/// One DM message. Soft-deleted messages arrive with text/imageData
/// null and render as a muted placeholder, like support chat.
class DmMessage {
  final String id;
  final String senderId;

  /// Sender display name when the server sends it (admin moderation
  /// view); null in the normal 1-1 thread where it is not needed.
  final String? senderName;
  final String text;
  final String? imageData;
  final bool isDeleted;
  final DateTime? createdAt;
  final DateTime? readAt;

  const DmMessage({
    required this.id,
    required this.senderId,
    this.senderName,
    this.text = '',
    this.imageData,
    this.isDeleted = false,
    this.createdAt,
    this.readAt,
  });

  bool get hasImage => imageData != null && imageData!.isNotEmpty;

  Uint8List? get imageBytes {
    if (!hasImage) return null;
    try {
      return base64Decode(imageData!);
    } catch (_) {
      return null;
    }
  }

  DmMessage copyWith(
          {bool? isDeleted,
          String? text,
          String? imageData,
          bool clearImage = false}) =>
      DmMessage(
        id: id,
        senderId: senderId,
        senderName: senderName,
        text: text ?? this.text,
        imageData: clearImage ? null : (imageData ?? this.imageData),
        isDeleted: isDeleted ?? this.isDeleted,
        createdAt: createdAt,
        readAt: readAt,
      );

  factory DmMessage.fromJson(Map<String, dynamic> json) {
    final sender = _map(json['sender']);
    return DmMessage(
      id: _str(json['id']) ?? '',
      senderId:
          _str(json['senderId'] ?? json['sender_id'] ?? sender?['id']) ?? '',
      senderName:
          _str(json['senderName'] ?? json['sender_name'] ?? sender?['name']),
      text: _str(json['text'] ?? json['message']) ?? '',
      imageData: _str(json['imageData'] ?? json['image_data']),
      isDeleted: _bool(json['isDeleted'] ?? json['is_deleted']),
      createdAt: _date(json['createdAt'] ?? json['created_at']),
      readAt: _date(json['readAt'] ?? json['read_at']),
    );
  }
}

/// A fetched thread: messages plus the other person and block state.
class DmThread {
  final List<DmMessage> messages;
  final DmUser? other;
  final bool blockedByMe;
  final bool blockedMe;

  const DmThread({
    this.messages = const [],
    this.other,
    this.blockedByMe = false,
    this.blockedMe = false,
  });

  factory DmThread.fromJson(Map<String, dynamic> json) {
    final other = _map(json['other'] ?? json['user'] ?? json['peer']);
    return DmThread(
      messages: _mapList(json['messages'])
          .map(DmMessage.fromJson)
          .where((m) => m.id.isNotEmpty)
          .toList(),
      other: other == null ? null : DmUser.fromJson(other),
      blockedByMe: _bool(json['blockedByMe'] ?? json['blocked_by_me']),
      blockedMe: _bool(json['blockedMe'] ?? json['blocked_me']),
    );
  }
}

/// One row of the admin moderation list. Parsed defensively: the two
/// participants may arrive as participants/users arrays, userA/userB,
/// or sender/receiver style fields.
class AdminDmConversation {
  final String id;
  final List<DmUser> participants;
  final int? messageCount;
  final DmLastMessage? lastMessage;
  final DateTime? updatedAt;

  const AdminDmConversation({
    required this.id,
    this.participants = const [],
    this.messageCount,
    this.lastMessage,
    this.updatedAt,
  });

  String get title {
    final names = participants
        .map((p) => p.name.trim())
        .where((n) => n.isNotEmpty)
        .toList();
    if (names.isEmpty) return 'Conversation';
    return names.join(' ↔ ');
  }

  factory AdminDmConversation.fromJson(Map<String, dynamic> json) {
    var participants = _mapList(json['participants'] ?? json['users'])
        .map(DmUser.fromJson)
        .toList();
    if (participants.isEmpty) {
      for (final key in const [
        'userA',
        'userB',
        'user1',
        'user2',
        'sender',
        'receiver',
        'other',
        'peer',
      ]) {
        final m = _map(json[key]);
        if (m != null) participants.add(DmUser.fromJson(m));
      }
    }
    // Flat name fields as a last resort (userAName / userBName …).
    if (participants.isEmpty) {
      for (final key in const [
        'userAName',
        'userBName',
        'senderName',
        'receiverName',
        'nameA',
        'nameB',
      ]) {
        final name = _str(json[key]);
        if (name != null) participants.add(DmUser(id: '', name: name));
      }
    }
    final last = _map(json['lastMessage'] ?? json['last_message']);
    return AdminDmConversation(
      id: _str(json['id'] ?? json['conversationId']) ?? '',
      participants: participants,
      messageCount: toIntOrNull(json['messageCount']) ??
          toIntOrNull(json['messagesCount']) ??
          toIntOrNull(json['count']) ??
          toIntOrNull(json['totalMessages']),
      lastMessage: last == null ? null : DmLastMessage.fromJson(last),
      updatedAt: _date(json['updatedAt'] ??
          json['updated_at'] ??
          json['lastActivityAt'] ??
          json['last_message_at'] ??
          json['createdAt'] ??
          json['created_at']),
    );
  }
}

/// Admin thread view: messages plus whoever the server identifies.
class AdminDmThread {
  final List<DmMessage> messages;
  final List<DmUser> participants;

  const AdminDmThread({this.messages = const [], this.participants = const []});

  factory AdminDmThread.fromJson(Map<String, dynamic> json) {
    final conversation = _map(json['conversation']);
    var participants = _mapList(json['participants'] ?? json['users'])
        .map(DmUser.fromJson)
        .toList();
    if (participants.isEmpty && conversation != null) {
      participants = AdminDmConversation.fromJson(conversation).participants;
    }
    return AdminDmThread(
      messages: _mapList(json['messages'])
          .map(DmMessage.fromJson)
          .where((m) => m.id.isNotEmpty)
          .toList(),
      participants: participants,
    );
  }
}

/// One accepted friend (GET /dm/friends `friends` rows).
class DmFriend {
  final DmUser user;
  final DateTime? since;
  const DmFriend({required this.user, this.since});

  factory DmFriend.fromJson(Map<String, dynamic> json) {
    // Row is the user itself plus `since`; tolerate a nested user too.
    final nested = _map(json['user'] ?? json['friend']);
    return DmFriend(
      user: DmUser.fromJson(nested ?? json),
      since: _date(json['since'] ?? json['createdAt'] ?? json['created_at']),
    );
  }
}

/// One pending friend request. [user] is the other person (the sender
/// for incoming, the recipient for outgoing).
class DmFriendRequest {
  final String id;
  final DmUser user;
  final DateTime? createdAt;
  const DmFriendRequest({required this.id, required this.user, this.createdAt});

  factory DmFriendRequest.fromJson(Map<String, dynamic> json,
      {required bool incoming}) {
    final other = _map(incoming
        ? (json['from'] ?? json['sender'] ?? json['user'])
        : (json['to'] ?? json['receiver'] ?? json['user']));
    return DmFriendRequest(
      id: _str(json['id']) ?? '',
      user: other == null
          ? const DmUser(id: '', name: '')
          : DmUser.fromJson(other),
      createdAt: _date(json['createdAt'] ?? json['created_at']),
    );
  }
}

/// GET /dm/friends answer, grouped for the Messenger segments.
class DmFriendsData {
  final List<DmFriend> friends;
  final List<DmFriendRequest> incoming;
  final List<DmFriendRequest> outgoing;
  const DmFriendsData({
    this.friends = const [],
    this.incoming = const [],
    this.outgoing = const [],
  });

  factory DmFriendsData.fromJson(Map<String, dynamic> json) => DmFriendsData(
        friends: _mapList(json['friends'])
            .map(DmFriend.fromJson)
            .where((f) => f.user.id.isNotEmpty)
            .toList(),
        incoming: _mapList(json['incoming'])
            .map((e) => DmFriendRequest.fromJson(e, incoming: true))
            .where((r) => r.id.isNotEmpty)
            .toList(),
        outgoing: _mapList(json['outgoing'])
            .map((e) => DmFriendRequest.fromJson(e, incoming: false))
            .where((r) => r.id.isNotEmpty)
            .toList(),
      );
}

/// Friendly BN/EN text for a DM failure. 403 is the blocking answer —
/// say that plainly instead of showing a raw server error.
String dmErrorMessage(Object error, LanguageController lang) {
  if (error is ApiException) {
    if (error.statusCode == 403) {
      return lang.t(
        'এই ইউজারের সঙ্গে এখন মেসেজ করা যাচ্ছে না (ব্লক করা আছে)।',
        'You cannot message this user right now (blocked).',
      );
    }
    return error.message;
  }
  return lang.t(
    'কিছু একটা সমস্যা হয়েছে। ইন্টারনেট চেক করে আবার চেষ্টা করুন।',
    'Something went wrong. Check your internet and try again.',
  );
}

/// All DM endpoints, grouped. Construct with the shared [ApiService]
/// (its JWT is injected by AuthProvider as usual).
class DmApi {
  DmApi(this._api);
  final ApiService _api;

  Future<List<DmConversation>> conversations() async {
    final data = await _api.getMap('/dm/conversations');
    return _mapList(data['conversations'])
        .map(DmConversation.fromJson)
        .where((c) => c.id.isNotEmpty)
        .toList();
  }

  /// People search for starting a new chat (name / User ID).
  Future<List<DmUser>> searchUsers(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    final data = await _api.getMap('/dm/users?q=$q');
    return _mapList(data['users'])
        .map(DmUser.fromJson)
        .where((u) => u.id.isNotEmpty)
        .toList();
  }

  /// Get-or-create the 1-1 conversation with [userId].
  /// Throws ApiException 403 when either side has blocked the other.
  Future<DmConversation> createConversation(String userId) async {
    final data = await _api.postMap('/dm/conversations', {'userId': userId});
    final conversation = _map(data['conversation']) ?? data;
    return DmConversation.fromJson(conversation);
  }

  /// Fetch a thread (also marks it read server-side).
  Future<DmThread> messages(String conversationId) async => DmThread.fromJson(
      await _api.getMap('/dm/conversations/$conversationId/messages'));

  Future<DmMessage> sendMessage(
    String conversationId, {
    String text = '',
    String? imageData,
  }) async {
    final data = await _api.postMap(
      '/dm/conversations/$conversationId/messages',
      {
        'text': text,
        if (imageData != null && imageData.isNotEmpty) 'imageData': imageData,
      },
    );
    return DmMessage.fromJson(_map(data['message']) ?? data);
  }

  /// Soft-delete my own message (placeholder stays for both sides).
  Future<void> deleteMessage(String messageId) =>
      _api.deleteMap('/dm/messages/$messageId');

  Future<void> block(String userId) =>
      _api.postMap('/dm/block', {'userId': userId});

  Future<void> unblock(String userId) =>
      _api.postMap('/dm/unblock', {'userId': userId});

  Future<List<DmUser>> blockedUsers() async {
    final data = await _api.getMap('/dm/blocked');
    return _mapList(data['users'])
        .map(DmUser.fromJson)
        .where((u) => u.id.isNotEmpty)
        .toList();
  }

  // -------------------------------------------------------- friends
  Future<DmFriendsData> friends() async =>
      DmFriendsData.fromJson(await _api.getMap('/dm/friends'));

  Future<void> sendFriendRequest(String userId) =>
      _api.postMap('/dm/friends/request', {'userId': userId});

  Future<void> acceptFriendRequest(String requestId) =>
      _api.postMap('/dm/friends/$requestId/accept');

  /// Reject an incoming request — and cancel my own outgoing one
  /// (same endpoint; the server deletes the pending row either way).
  Future<void> rejectFriendRequest(String requestId) =>
      _api.postMap('/dm/friends/$requestId/reject');

  Future<void> removeFriend(String userId) =>
      _api.postMap('/dm/friends/remove', {'userId': userId});

  // ---------------------------------------------------------- admin
  Future<List<AdminDmConversation>> adminConversations() async {
    final data = await _api.getMap('/admin/dm/conversations');
    return _mapList(data['conversations'])
        .map(AdminDmConversation.fromJson)
        .where((c) => c.id.isNotEmpty)
        .toList();
  }

  Future<AdminDmThread> adminMessages(String conversationId) async =>
      AdminDmThread.fromJson(await _api
          .getMap('/admin/dm/conversations/$conversationId/messages'));

  Future<void> adminDeleteConversation(String conversationId) =>
      _api.deleteMap('/admin/dm/conversations/$conversationId');
}
