import 'dart:convert';
import 'dart:typed_data';

import 'json_num.dart';

/// Author of a feed post / comment, as joined in by the server.
class FeedAuthor {
  final String id;
  final String name;

  /// Permanent sequential User ID (shown as "User ID: #<userNo>").
  final int? userNo;

  /// Profile photo as base64 JPEG; null when the user has none.
  final String? avatarData;

  /// Posting-ban state; only present in the admin moderation list.
  final bool canPost;

  const FeedAuthor({
    required this.id,
    required this.name,
    this.userNo,
    this.avatarData,
    this.canPost = true,
  });

  factory FeedAuthor.fromJson(Map<String, dynamic> json) {
    final avatar = (json['avatarData'] ?? json['avatar_data'])?.toString();
    return FeedAuthor(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      avatarData: (avatar == null || avatar.isEmpty) ? null : avatar,
      canPost: json['canPost'] != false && json['can_post'] != false,
    );
  }
}

/// One community Feed post: text and/or one image, with like/comment
/// counts and whether the logged-in user liked it. The server is the
/// source of truth for every count; the app only mirrors it.
class FeedPost {
  final String id;
  final String text;

  /// Base64 JPEG stored in the database like banner images; null = no image.
  final String? imageData;
  final DateTime? createdAt;
  final FeedAuthor author;
  final int likeCount;
  final int commentCount;
  final bool likedByMe;

  const FeedPost({
    required this.id,
    required this.text,
    this.imageData,
    this.createdAt,
    required this.author,
    this.likeCount = 0,
    this.commentCount = 0,
    this.likedByMe = false,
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

  FeedPost copyWith({int? likeCount, int? commentCount, bool? likedByMe}) =>
      FeedPost(
        id: id,
        text: text,
        imageData: imageData,
        createdAt: createdAt,
        author: author,
        likeCount: likeCount ?? this.likeCount,
        commentCount: commentCount ?? this.commentCount,
        likedByMe: likedByMe ?? this.likedByMe,
      );

  factory FeedPost.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] ?? json['created_at'];
    final rawAuthor = json['author'];
    final image = (json['imageData'] ?? json['image_data'])?.toString();
    return FeedPost(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      imageData: (image == null || image.isEmpty) ? null : image,
      createdAt: rawDate == null ? null : DateTime.tryParse(rawDate.toString()),
      author: rawAuthor is Map
          ? FeedAuthor.fromJson(rawAuthor.cast<String, dynamic>())
          : const FeedAuthor(id: '', name: ''),
      likeCount: toIntOrNull(json['likeCount']) ??
          toIntOrNull(json['like_count']) ??
          0,
      commentCount: toIntOrNull(json['commentCount']) ??
          toIntOrNull(json['comment_count']) ??
          0,
      likedByMe: json['likedByMe'] == true || json['liked_by_me'] == true,
    );
  }
}

/// One comment under a feed post.
class FeedComment {
  final String id;
  final String postId;
  final String text;
  final DateTime? createdAt;
  final FeedAuthor author;

  const FeedComment({
    required this.id,
    required this.postId,
    required this.text,
    this.createdAt,
    required this.author,
  });

  factory FeedComment.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] ?? json['created_at'];
    final rawAuthor = json['author'];
    return FeedComment(
      id: json['id']?.toString() ?? '',
      postId: (json['postId'] ?? json['post_id'])?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      createdAt: rawDate == null ? null : DateTime.tryParse(rawDate.toString()),
      author: rawAuthor is Map
          ? FeedAuthor.fromJson(rawAuthor.cast<String, dynamic>())
          : const FeedAuthor(id: '', name: ''),
    );
  }
}

/// One 24-hour Feed story: a photo and/or short text. Expired stories
/// are never sent by the server, so anything parsed here is live.
class FeedStory {
  final String id;
  final String? imageData;
  final String text;
  final DateTime? createdAt;
  final DateTime? expiresAt;

  const FeedStory({
    required this.id,
    this.imageData,
    this.text = '',
    this.createdAt,
    this.expiresAt,
  });

  Uint8List? get imageBytes {
    final data = imageData;
    if (data == null || data.isEmpty) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  factory FeedStory.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic raw) =>
        raw == null ? null : DateTime.tryParse(raw.toString());
    final image = (json['imageData'] ?? json['image_data'])?.toString();
    return FeedStory(
      id: json['id']?.toString() ?? '',
      imageData: (image == null || image.isEmpty) ? null : image,
      text: json['text']?.toString() ?? '',
      createdAt: parseDate(json['createdAt'] ?? json['created_at']),
      expiresAt: parseDate(json['expiresAt'] ?? json['expires_at']),
    );
  }
}

/// All live stories of one author, oldest first (watch order).
class StoryGroup {
  final FeedAuthor user;
  final List<FeedStory> stories;

  const StoryGroup({required this.user, required this.stories});

  factory StoryGroup.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    final rawStories = json['stories'];
    return StoryGroup(
      user: rawUser is Map
          ? FeedAuthor.fromJson(rawUser.cast<String, dynamic>())
          : const FeedAuthor(id: '', name: ''),
      stories: rawStories is List
          ? rawStories
              .whereType<Map>()
              .map((e) => FeedStory.fromJson(e.cast<String, dynamic>()))
              .toList()
          : const [],
    );
  }
}
