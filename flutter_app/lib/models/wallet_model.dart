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
        totalBalance: (json['totalBalance'] as num?)?.toDouble() ??
            (json['balance'] as num?)?.toDouble() ??
            0,
        availableBalance:
            (json['availableBalance'] as num?)?.toDouble() ?? 0,
        pendingBalance: (json['pendingBalance'] as num?)?.toDouble() ?? 0,
        welcomeBonus: (json['welcomeBonus'] as num?)?.toDouble() ?? 0,
        taskEarnings: (json['taskEarnings'] as num?)?.toDouble() ?? 0,
        referralEarnings:
            (json['referralEarnings'] as num?)?.toDouble() ?? 0,
        totalWithdrawn: (json['totalWithdrawn'] as num?)?.toDouble() ?? 0,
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
        amount: (json['amount'] as num?)?.toDouble() ?? 0,
        status: json['status']?.toString() ?? 'completed',
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString())
            : null,
      );
}
