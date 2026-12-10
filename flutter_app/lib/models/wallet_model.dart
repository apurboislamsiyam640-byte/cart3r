import 'json_num.dart';

class Wallet {
  final double totalBalance;
  final double availableBalance;
  final double pendingBalance;
  final double welcomeBonus;
  final double taskEarnings;
  final double referralEarnings;
  final double totalWithdrawn;

  const Wallet({
    this.totalBalance = 0,
    this.availableBalance = 0,
    this.pendingBalance = 0,
    this.welcomeBonus = 0,
    this.taskEarnings = 0,
    this.referralEarnings = 0,
    this.totalWithdrawn = 0,
  });

  factory Wallet.fromJson(Map<String, dynamic> json) => Wallet(
        totalBalance: toDoubleOrNull(json['totalBalance']) ??
            toDoubleOrNull(json['balance']) ??
            0,
        availableBalance:
            toDoubleOrNull(json['availableBalance']) ?? 0,
        pendingBalance: toDoubleOrNull(json['pendingBalance']) ?? 0,
        welcomeBonus: toDoubleOrNull(json['welcomeBonus']) ?? 0,
        taskEarnings: toDoubleOrNull(json['taskEarnings']) ?? 0,
        referralEarnings:
            toDoubleOrNull(json['referralEarnings']) ?? 0,
        totalWithdrawn: toDoubleOrNull(json['totalWithdrawn']) ?? 0,
      );
}

class WalletTransaction {
  final String id;
  final String type; // welcome_bonus | task_reward | referral_bonus | withdrawal | daily_bonus
  final String title;
  final double amount; // positive = credit, negative = debit
  final String status; // pending | approved | rejected | paid | completed
  final DateTime? createdAt;

  const WalletTransaction({
    required this.id,
    required this.type,
    required this.title,
    required this.amount,
    this.status = 'completed',
    this.createdAt,
  });

  bool get isCredit => amount >= 0;

  factory WalletTransaction.fromJson(Map<String, dynamic> json) =>
      WalletTransaction(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        title: json['title']?.toString() ??
            json['description']?.toString() ??
            json['type']?.toString() ??
            '',
        amount: toDoubleOrNull(json['amount']) ?? 0,
        status: json['status']?.toString() ?? 'completed',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString())
            : null,
      );
}
