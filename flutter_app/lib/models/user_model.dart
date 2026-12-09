class AppUser {
  final String id;
  final String name;
  final String email; // Gmail address used at registration
  final String whatsapp; // WhatsApp mobile number
  final String referralCode;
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
    this.role = 'user',
    this.status = 'active',
    this.verified = false,
    this.totalTasks = 0,
    this.totalEarnings = 0,
    this.successRate = 0,
  });

  bool get isAdmin => role == 'admin';
  bool get isSuspended => status == 'suspended';

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        whatsapp: json['whatsapp']?.toString() ??
            json['phone']?.toString() ??
            '',
        referralCode: json['referralCode']?.toString() ?? '',
        role: json['role']?.toString() ?? 'user',
        status: json['status']?.toString() ?? 'active',
        verified: json['verified'] == true,
        totalTasks: (json['totalTasks'] as num?)?.toInt() ?? 0,
        totalEarnings: (json['totalEarnings'] as num?)?.toDouble() ?? 0,
        successRate: (json['successRate'] as num?)?.toDouble() ?? 0,
      );
}
