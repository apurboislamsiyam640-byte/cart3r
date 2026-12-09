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
  final String role; // "user" | "admin" — assigned by the server only
  final String status; // "active" | "suspended"
  final bool verified; // stays false: no OTP verification is performed
  final int totalTasks;
  final double totalEarnings;
  final double successRate;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.whatsapp,
    required this.referralCode,
    this.userNo,
    this.avatarData,
    this.role = 'user',
    this.status = 'active',
    this.verified = false,
    this.totalTasks = 0,
    this.totalEarnings = 0,
    this.successRate = 0,
  });

  bool get isAdmin => role == 'admin';
  bool get isSuspended => status == 'suspended';
  bool get hasAvatar => avatarData != null && avatarData!.isNotEmpty;

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final avatar = (json['avatarData'] ?? json['avatar_data'])?.toString();
    return AppUser(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      whatsapp: json['whatsapp']?.toString() ??
          json['phone']?.toString() ??
          '',
      referralCode: json['referralCode']?.toString() ?? '',
      userNo: (json['userNo'] as num?)?.toInt() ??
          (json['user_no'] as num?)?.toInt(),
      avatarData: (avatar == null || avatar.isEmpty) ? null : avatar,
      role: json['role']?.toString() ?? 'user',
      status: json['status']?.toString() ?? 'active',
      verified: json['verified'] == true,
      totalTasks: (json['totalTasks'] as num?)?.toInt() ?? 0,
      totalEarnings: (json['totalEarnings'] as num?)?.toDouble() ?? 0,
      successRate: (json['successRate'] as num?)?.toDouble() ?? 0,
    );
  }
}
