import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/withdrawal_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../screens/wallet_screen.dart';

/// Admin: withdrawal requests. Pending requests can be approved (-> Paid,
/// the server marks the transaction exactly once so it cannot be paid
/// twice) or rejected (amount returns to the user's available balance,
/// server-side).
class AdminWithdrawalsScreen extends StatefulWidget {
  const AdminWithdrawalsScreen({super.key});

  @override
  State<AdminWithdrawalsScreen> createState() =>
      _AdminWithdrawalsScreenState();
}

class _AdminWithdrawalsScreenState extends State<AdminWithdrawalsScreen> {
  List<Withdrawal> _items = const [];
  bool _loading = true;
  String? _error;
  String _status = 'pending';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items =
          await context.read<ApiService>().adminWithdrawals(status: _status);
      if (mounted) {
        setState(() {
          _items = items;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _decide(Withdrawal w, bool approve) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(approve ? 'উইথড্র অনুমোদন করবেন?' : 'উইথড্র বাতিল করবেন?'),
        content: Text(
          '${w.userName ?? 'ইউজার'} • ${w.method.label}\n'
          '${w.accountNumber} • ${formatTaka(w.amount)}\n\n'
          '${approve ? 'অনুমোদন করলে অবস্থা Paid হবে এবং এই টাকা আর দ্বিতীয়বার দেওয়া যাবে না।' : 'বাতিল করলে টাকা ইউজারের ব্যালেন্সে ফিরে যাবে।'}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('না')),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('হ্যাঁ, নিশ্চিত')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<ApiService>()
          .adminDecideWithdrawal(w.id, approve: approve);
      if (mounted) {
        showMessage(context,
            approve ? 'উইথড্র Paid করা হয়েছে।' : 'উইথড্র বাতিল করা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('উইথড্র রিকোয়েস্ট')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  for (final s in ['pending', 'paid', 'rejected'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () {
                          setState(() => _status = s);
                          _load();
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 15, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: _status == s
                                ? AppColors.primaryGradient
                                : null,
                            color: _status == s
                                ? null
                                : Colors.white.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: _status == s
                                    ? Colors.transparent
                                    : Colors.white.withOpacity(0.18)),
                          ),
                          child: Text(
                            switch (s) {
                              'pending' => 'Pending',
                              'paid' => 'Paid',
                              _ => 'Rejected',
                            },
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _status == s
                                    ? Colors.white
                                    : AppColors.textMuted),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off,
                          message: _error!,
                          onRetry: _load)
                      : _items.isEmpty
                          ? const EmptyState(
                              icon: Icons.payments_outlined,
                              message: 'এই অবস্থায় কোনো উইথড্র নেই।')
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: _items.length,
                                itemBuilder: (context, i) {
                                  final w = _items[i];
                                  final date = w.createdAt;
                                  final dateText = date == null
                                      ? ''
                                      : ' • ${date.day}/${date.month}/${date.year}';
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: GlassCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              // White method tile (sample style)
                                              Container(
                                                width: 52,
                                                height: 52,
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(13),
                                                ),
                                                alignment: Alignment.center,
                                                child: Text(
                                                  methodShortName(w.method),
                                                  style: TextStyle(
                                                    color: methodBrandColor(
                                                        w.method),
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w900,
                                                    fontStyle: FontStyle.italic,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                        w.userName ?? 'ইউজার',
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)),
                                                    Text(
                                                      '${formatTaka(w.amount)} • ${methodShortName(w.method)}',
                                                      style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              methodBrandColor(
                                                                  w.method)),
                                                    ),
                                                    if (w.paymentPhone != null ||
                                                        w.paymentMatchPin !=
                                                            null)
                                                      Text(
                                                        '${w.paymentProfileName ?? '-'} • Phone: ${w.paymentPhone ?? '-'} • Match Pin: ${w.paymentMatchPin ?? '-'}',
                                                        style: const TextStyle(
                                                            color: AppColors
                                                                .green,
                                                            fontSize: 12.5,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700),
                                                      ),
                                                    Text(
                                                      'bKash: ${w.bkashProfileName ?? '-'} / ${w.bkashPhone ?? '-'} / ${w.bkashMatchPin ?? '-'}  •  Nagad: ${w.nagadProfileName ?? '-'} / ${w.nagadPhone ?? '-'} / ${w.nagadMatchPin ?? '-'}',
                                                      style: const TextStyle(
                                                          color: AppColors
                                                              .textMuted,
                                                          fontSize: 12),
                                                    ),
                                                    Text(
                                                      '${w.accountNumber}$dateText',
                                                      style: const TextStyle(
                                                          color: AppColors
                                                              .textMuted,
                                                          fontSize: 12.5),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              StatusPill(
                                                label: w.isPending
                                                    ? 'Pending'
                                                    : w.status,
                                                color: w.status == 'paid'
                                                    ? AppColors.green
                                                    : w.status == 'rejected'
                                                        ? AppColors.danger
                                                        : AppColors.orange,
                                              ),
                                            ],
                                          ),
                                          if (w.isPending) ...[
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      gradient: AppColors
                                                          .successGradient,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                    ),
                                                    child: ElevatedButton.icon(
                                                      onPressed: () =>
                                                          _decide(w, true),
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor:
                                                            Colors.transparent,
                                                        shadowColor:
                                                            Colors.transparent,
                                                      ),
                                                      icon: const Icon(
                                                          Icons.check,
                                                          size: 18),
                                                      label: const Text(
                                                          'Approve'),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    onPressed: () =>
                                                        _decide(w, false),
                                                    style: OutlinedButton
                                                        .styleFrom(
                                                      side: const BorderSide(
                                                          color:
                                                              AppColors.danger),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(12),
                                                      ),
                                                    ),
                                                    icon: const Icon(Icons.close,
                                                        size: 18,
                                                        color:
                                                            AppColors.danger),
                                                    label: const Text('Reject',
                                                        style: TextStyle(
                                                            color: AppColors
                                                                .danger)),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
