import 'dart:convert';
import 'dart:typed_data';

import '../dm/dm_api.dart';
import '../models/feed_post.dart';
import '../models/json_num.dart';
import '../services/api_service.dart';

/// Typed wrappers for Facebook-like public profile pages (v1.3.0).
///
/// Contract (backend is the source of truth):
///   GET   /users/:id/profile   -> {profile:{...}, posts:[feed-post...]}
///   PATCH /users/me/profile    {bio, about, coverData, name, avatarData}
///                              -> {profile:{...}}
///
/// Privacy: a profile payload carries only public identity — id, name,
/// userNo, avatarData, coverData, bio, about, isSelf, joinedAt,
/// postCount. WhatsApp numbers and Gmail addresses are never part of
/// this feature and are never parsed or shown here, even if a payload
/// contained them.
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

/// One user's public profile. Deliberately has NO whatsapp/gmail fields.
class PublicProfile {
  final String id;
  final String name;

  /// Permanent sequential User ID (shown as "User ID: #<userNo>").
  final int? userNo;

  /// Profile photo as base64 JPEG; null when the user has none.
  final String? avatarData;

  /// Cover photo as base64 JPEG; null = gradient fallback header.
  final String? coverData;

  /// Short one-line bio (max 150 chars, enforced on edit); '' = none.
  final String bio;

  /// Longer About text (max 1000 chars, enforced on edit); '' = none,
  /// and the About section is hidden entirely.
  final String about;

  /// Server-decided: true when this is the logged-in user's own profile.
  final bool isSelf;

  /// Registration time; null when the payload does not carry it.
  final DateTime? joinedAt;

  /// Total live feed posts by this user; null when not sent (callers
  /// fall back to the length of the posts list they received).
  final int? postCount;

  const PublicProfile({
    required this.id,
    required this.name,
    this.userNo,
    this.avatarData,
    this.coverData,
    this.bio = '',
    this.about = '',
    this.isSelf = false,
    this.joinedAt,
    this.postCount,
  });

  bool get hasBio => bio.trim().isNotEmpty;
  bool get hasAbout => about.trim().isNotEmpty;
  bool get hasCover => coverData != null && coverData!.isNotEmpty;

  /// Decoded cover bytes for Image.memory; null when missing/corrupt.
  Uint8List? get coverBytes {
    if (!hasCover) return null;
    try {
      return base64Decode(coverData!);
    } catch (_) {
      return null;
    }
  }

  /// The same person as a [DmUser], for the shared Message/call actions.
  DmUser get dmUser => DmUser(
        id: id,
        name: name,
        userNo: userNo,
        avatarData: avatarData,
      );

  factory PublicProfile.fromJson(Map<String, dynamic> json) {
    return PublicProfile(
      id: _str(json['id'] ?? json['userId'] ?? json['user_id']) ?? '',
      name: _str(json['name'] ?? json['full_name']) ?? '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      avatarData: _str(json['avatarData'] ?? json['avatar_data']),
      coverData: _str(json['coverData'] ?? json['cover_data']),
      bio: _str(json['bio']) ?? '',
      about: _str(json['about']) ?? '',
      isSelf: _bool(json['isSelf'] ?? json['is_self']),
      joinedAt: _date(json['joinedAt'] ??
          json['joined_at'] ??
          json['createdAt'] ??
          json['created_at']),
      postCount: toIntOrNull(json['postCount']) ??
          toIntOrNull(json['post_count']) ??
          toIntOrNull(json['postsCount']),
    );
  }
}

/// A fetched profile page: the profile plus that user's feed posts
/// (same shape as the Community Feed, newest first).
class ProfilePage {
  final PublicProfile profile;
  final List<FeedPost> posts;

  const ProfilePage({required this.profile, this.posts = const []});

  factory ProfilePage.fromJson(Map<String, dynamic> json) {
    final rawProfile = _map(json['profile']) ?? json;
    final rawPosts = json['posts'];
    return ProfilePage(
      profile: PublicProfile.fromJson(rawProfile),
      posts: rawPosts is List
          ? rawPosts
              .whereType<Map>()
              .map((e) => FeedPost.fromJson(e.cast<String, dynamic>()))
              .where((p) => p.id.isNotEmpty)
              .toList()
          : const [],
    );
  }
}

/// All profile endpoints, grouped. Construct with the shared
/// [ApiService] (its JWT is injected by AuthProvider as usual).
class ProfileApi {
  ProfileApi(this._api);
  final ApiService _api;

  /// GET /users/:id/profile — any user's public profile + their posts.
  Future<ProfilePage> profile(String userId) async {
    final data =
        await _api.getMap('/users/${Uri.encodeComponent(userId)}/profile');
    return ProfilePage.fromJson(data);
  }

  /// PATCH /users/me/profile — save my own profile edits. Only the
  /// fields present in [changes] are sent; an explicit null value
  /// (e.g. `coverData: null`) clears that field server-side. Returns
  /// the fresh profile.
  Future<PublicProfile> updateMyProfile(Map<String, dynamic> changes) async {
    final data = await _api.patchMap('/users/me/profile', changes);
    return PublicProfile.fromJson(_map(data['profile']) ?? data);
  }
}
