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
  final String? paymentPhone;
  final String? paymentMatchPin;
  final String? paymentProfileName;
  final String? bkashPhone;
  final String? bkashProfileName;
  final String? bkashMatchPin;
  final String? nagadPhone;
  final String? nagadProfileName;
  final String? nagadMatchPin;
  final DateTime? createdAt;

  const Withdrawal({
    required this.id,
    required this.method,
    required this.accountNumber,
    required this.amount,
    this.status = 'pending',
    this.userName,
    this.paymentPhone,
    this.paymentMatchPin,
    this.paymentProfileName,
    this.bkashPhone,
    this.bkashProfileName,
    this.bkashMatchPin,
    this.nagadPhone,
    this.nagadProfileName,
    this.nagadMatchPin,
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
        paymentPhone: json['paymentPhone']?.toString() ??
            (json['user'] as Map?)?['paymentPhone']?.toString(),
        paymentMatchPin: json['paymentMatchPin']?.toString(),
        paymentProfileName: json['paymentProfileName']?.toString(),
        bkashPhone: json['bkashPhone']?.toString() ??
            (json['user'] as Map?)?['bkashPhone']?.toString(),
        bkashProfileName: json['bkashProfileName']?.toString() ??
            (json['user'] as Map?)?['bkashProfileName']?.toString(),
        bkashMatchPin: json['bkashMatchPin']?.toString() ??
            (json['user'] as Map?)?['bkashMatchPin']?.toString(),
        nagadPhone: json['nagadPhone']?.toString() ??
            (json['user'] as Map?)?['nagadPhone']?.toString(),
        nagadProfileName: json['nagadProfileName']?.toString() ??
            (json['user'] as Map?)?['nagadProfileName']?.toString(),
        nagadMatchPin: json['nagadMatchPin']?.toString() ??
            (json['user'] as Map?)?['nagadMatchPin']?.toString(),
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString())
            : null,
      );
}
