import 'json_num.dart';

enum WithdrawMethod { bkash, nagad, rocket }

extension WithdrawMethodX on WithdrawMethod {
  String get label => switch (this) {
        WithdrawMethod.bkash => 'বিকাশ (bKash)',
        WithdrawMethod.nagad => 'নগদ (Nagad)',
        WithdrawMethod.rocket => 'রকেট (Rocket)',
      };

  String get apiValue => switch (this) {
        WithdrawMethod.bkash => 'bkash',
        WithdrawMethod.nagad => 'nagad',
        WithdrawMethod.rocket => 'rocket',
      };

  static WithdrawMethod fromApi(String? value) => switch (value) {
        'nagad' => WithdrawMethod.nagad,
        'rocket' => WithdrawMethod.rocket,
        _ => WithdrawMethod.bkash,
      };
}

class Withdrawal {
  final String id;
  final WithdrawMethod method;
  final String accountNumber;
  final double amount;

  /// pending | processing | approved | rejected | paid
  final String status;
  final String? userName;
  final DateTime? createdAt;

  const Withdrawal({
    required this.id,
    required this.method,
    required this.accountNumber,
    required this.amount,
    this.status = 'pending',
    this.userName,
    this.createdAt,
  });

  bool get isPending => status == 'pending' || status == 'processing';

  factory Withdrawal.fromJson(Map<String, dynamic> json) => Withdrawal(
        id: json['id']?.toString() ?? '',
        method: WithdrawMethodX.fromApi(json['method']?.toString()),
        accountNumber: json['accountNumber']?.toString() ?? '',
        amount: toDoubleOrNull(json['amount']) ?? 0,
        status: json['status']?.toString() ?? 'pending',
        userName: (json['user'] as Map?)?['name']?.toString() ??
            json['userName']?.toString(),
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString())
            : null,
      );
}
