import 'json_num.dart';

class AppUser {
  final String id;
  final String name;
  final String email; // Gmail address used at registration
  final String whatsapp; // WhatsApp mobile number
  final String referralCode;

  /// Permanent sequential User ID assigned by the server at registration
  /// (shown as "User ID: #<userNo>"). Read-only: it can never be changed.
  final int? userNo;

  /// Profile photo as a base64 JPEG string, stored on the server (in the
  /// database, not as a file). Null when the user has not set a photo.
  final String? avatarData;

  /// Public-profile fields (v1.3.0), shown on the Facebook-like profile
  /// page: cover photo (base64 JPEG, null = gradient fallback), short
  /// bio line and longer About text ('' = not set). Parsed when the
  /// server sends them (e.g. in /auth/me); the profile page itself
  /// always re-fetches GET /users/:id/profile for the fresh values.
  final String? coverData;
  final String bio;
  final String about;
  final String role; // "user" | "admin" — assigned by the server only
  final String status; // "active" | "suspended"
  final bool verified; // stays false: no OTP verification is performed

  /// Telegram join gate state, decided by the server only: [telegramLinked]
  /// = the user started the bot with their personal code; [telegramJoined]
  /// = the server verified channel membership via the Telegram Bot API.
  final bool telegramLinked;
  final bool telegramJoined;
  final int totalTasks;
  final double totalEarnings;
  final double successRate;

  /// Registration time (server `created_at`). Used by the admin user list
  /// to show the joined date; null for payloads that don't carry it.
  final DateTime? createdAt;
  /// Payment Profile (owner/admin payloads only).
  final String? bkashPhone;
  final String? bkashProfileName;
  final String? bkashMatchPin;
  final String? nagadPhone;
  final String? nagadProfileName;
  final String? nagadMatchPin;
  final bool isOnline;
  final DateTime? lastSeenAt;
  final double? totalEarned;
  final int? approvedTasks;
  final double? currentBalance;
  final double? totalWithdrawn;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.whatsapp,
    required this.referralCode,
    this.userNo,
    this.avatarData,
    this.coverData,
    this.bio = '',
    this.about = '',
    this.role = 'user',
    this.status = 'active',
    this.verified = false,
    this.telegramLinked = false,
    this.telegramJoined = false,
    this.totalTasks = 0,
    this.totalEarnings = 0,
    this.successRate = 0,
    this.createdAt,
    this.bkashPhone,
    this.bkashProfileName,
    this.bkashMatchPin,
    this.nagadPhone,
    this.nagadProfileName,
    this.nagadMatchPin,
    this.isOnline = false,
    this.lastSeenAt,
    this.totalEarned,
    this.approvedTasks,
    this.currentBalance,
    this.totalWithdrawn,
  });

  bool get isAdmin => role == 'admin';
  bool get isSuspended => status == 'suspended';
  bool get hasAvatar => avatarData != null && avatarData!.isNotEmpty;
  bool get hasCover => coverData != null && coverData!.isNotEmpty;

  /// Copy with profile-page fields replaced. [clearCover] removes the
  /// cover photo (a plain null [coverData] means "unchanged", matching
  /// how profile edits are sent to the server).
  AppUser copyWith({
    String? name,
    String? avatarData,
    String? coverData,
    bool clearCover = false,
    String? bio,
    String? about,
  }) =>
      AppUser(
        id: id,
        name: name ?? this.name,
        email: email,
        whatsapp: whatsapp,
        referralCode: referralCode,
        userNo: userNo,
        avatarData: avatarData ?? this.avatarData,
        coverData: clearCover ? null : (coverData ?? this.coverData),
        bio: bio ?? this.bio,
        about: about ?? this.about,
        role: role,
        status: status,
        verified: verified,
        telegramLinked: telegramLinked,
        telegramJoined: telegramJoined,
        totalTasks: totalTasks,
        totalEarnings: totalEarnings,
        successRate: successRate,
        createdAt: createdAt,
        bkashPhone: bkashPhone,
        bkashProfileName: bkashProfileName,
        bkashMatchPin: bkashMatchPin,
        nagadPhone: nagadPhone,
        nagadProfileName: nagadProfileName,
        nagadMatchPin: nagadMatchPin,
        isOnline: isOnline,
        lastSeenAt: lastSeenAt,
        totalEarned: totalEarned,
        approvedTasks: approvedTasks,
        currentBalance: currentBalance,
        totalWithdrawn: totalWithdrawn,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'name': name, 'email': email, 'whatsapp': whatsapp,
        'referralCode': referralCode, 'userNo': userNo,
        'avatarData': avatarData, 'coverData': coverData,
        'bio': bio, 'about': about, 'role': role, 'status': status,
        'verified': verified, 'telegramLinked': telegramLinked,
        'telegramJoined': telegramJoined,
        'createdAt': createdAt?.toIso8601String(),
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final avatar = (json['avatarData'] ?? json['avatar_data'])?.toString();
    final cover = (json['coverData'] ?? json['cover_data'])?.toString();
    return AppUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      whatsapp: json['whatsapp']?.toString() ?? json['phone']?.toString() ?? '',
      referralCode: json['referralCode']?.toString() ?? '',
      userNo: toIntOrNull(json['userNo']) ?? toIntOrNull(json['user_no']),
      avatarData: (avatar == null || avatar.isEmpty) ? null : avatar,
      coverData: (cover == null || cover.isEmpty) ? null : cover,
      bio: json['bio']?.toString() ?? '',
      about: json['about']?.toString() ?? '',
      role: json['role']?.toString() ?? 'user',
      status: json['status']?.toString() ?? 'active',
      verified: json['verified'] == true,
      telegramLinked:
          json['telegramLinked'] == true || json['telegram_linked'] == true,
      telegramJoined:
          json['telegramJoined'] == true || json['telegram_joined'] == true,
      totalTasks: toIntOrNull(json['totalTasks']) ?? 0,
      totalEarnings: toDoubleOrNull(json['totalEarnings']) ?? 0,
      successRate: toDoubleOrNull(json['successRate']) ?? 0,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ??
          json['created_at']?.toString() ??
          ''),
      bkashPhone: json['bkashPhone']?.toString(),
      bkashProfileName: json['bkashProfileName']?.toString(),
      bkashMatchPin: json['bkashMatchPin']?.toString(),
      nagadPhone: json['nagadPhone']?.toString(),
      nagadProfileName: json['nagadProfileName']?.toString(),
      nagadMatchPin: json['nagadMatchPin']?.toString(),
      isOnline: json['isOnline'] == true || json['is_online'] == true,
      lastSeenAt: DateTime.tryParse(json['lastSeenAt']?.toString() ?? ''),
      totalEarned: toDoubleOrNull(json['totalEarned']),
      approvedTasks: toIntOrNull(json['approvedTasks']),
      currentBalance: toDoubleOrNull(json['currentBalance']),
      totalWithdrawn: toDoubleOrNull(json['totalWithdrawn']),
    );
  }
}
