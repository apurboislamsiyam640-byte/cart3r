import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/wallet_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'withdraw_screen.dart';

/// My Wallet: balances (incl. a clear Welcome Bonus breakdown), totals and
/// the full transaction history. All figures come from the server — the
/// app never calculates or alters money locally.
class WalletScreen extends StatefulWidget {
  final bool standalone;
  const WalletScreen({super.key, this.standalone = false});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Wallet? _wallet;
  List<WalletTransaction> _transactions = const [];
  bool _loading = true;
  String? _error;
  String _filter = 'all'; // all | earned | withdrawn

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
      final api = context.read<ApiService>();
      final wallet = await api.wallet();
      var tx = const <WalletTransaction>[];
      try {
        tx = await api.transactions();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _wallet = wallet;
          _transactions = tx;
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

  @override
  Widget build(BuildContext context) {
    final w = _wallet;
    final filtered = _transactions.where((t) {
      if (_filter == 'earned') return t.isCredit;
      if (_filter == 'withdrawn') return t.type == 'withdrawal';
      return true;
    }).toList();

    final content = SafeArea(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyState(
                  icon: Icons.cloud_off, message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      const Center(
                        child: Text('আমার ওয়ালেট',
                            style: TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 14),
                      GlassCard(
                        gradient: AppColors.balanceGradient,
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.account_balance_wallet,
                                    color: Colors.white70),
                                SizedBox(width: 8),
                                Text('মোট ব্যালেন্স',
                                    style: TextStyle(color: Colors.white70)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(formatTaka(w?.totalBalance ?? 0),
                                style: const TextStyle(
                                    fontSize: 30, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            Text(
                              'তোলার যোগ্য: ${formatTaka(w?.availableBalance ?? 0)}',
                              style: const TextStyle(color: Colors.white70),
                            ),
                            if ((w?.welcomeBonus ?? 0) > 0) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                      color: Colors.white.withOpacity(0.35)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.celebration,
                                        size: 16, color: Color(0xFFFFC93C)),
                                    const SizedBox(width: 6),
                                    Text(
                                      'ওয়েলকাম বোনাস ${formatTaka(w!.welcomeBonus)} যোগ হয়েছে',
                                      style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              icon: Icons.check_circle,
                              color: AppColors.green,
                              label: 'মোট তোলা হয়েছে',
                              value: formatTaka(w?.totalWithdrawn ?? 0),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              icon: Icons.schedule,
                              color: AppColors.electricBlue,
                              label: 'পেন্ডিং',
                              value: formatTaka(w?.pendingBalance ?? 0),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      GlassCard(
                        child: Column(
                          children: [
                            _BreakdownRow('টাস্ক থেকে আয়',
                                formatTaka(w?.taskEarnings ?? 0)),
                            const Divider(height: 18),
                            _BreakdownRow('রেফারেল থেকে আয়',
                                formatTaka(w?.referralEarnings ?? 0)),
                            const Divider(height: 18),
                            _BreakdownRow('ওয়েলকাম বোনাস',
                                formatTaka(w?.welcomeBonus ?? 0)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      GradientButton(
                        label: 'উইথড্র রিকোয়েস্ট করুন',
                        icon: Icons.arrow_forward,
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(
                                builder: (_) => const WithdrawScreen()))
                            .then((_) => _load()),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          const Expanded(
                            child: Text('সাম্প্রতিক লেনদেন',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w700)),
                          ),
                          _filterChip('সব', 'all'),
                          _filterChip('আয়', 'earned'),
                          _filterChip('তোলা', 'withdrawn'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (filtered.isEmpty)
                        const EmptyState(
                          icon: Icons.receipt_long_outlined,
                          message: 'এখনো কোনো লেনদেন নেই।',
                        )
                      else
                        for (final tx in filtered) _TxTile(tx: tx),
                    ],
                  ),
                ),
    );

    if (!widget.standalone) return content;
    return GradientScaffold(
      appBar: AppBar(title: const Text('আমার ওয়ালেট')),
      body: content,
    );
  }

  Widget _filterChip(String label, String value) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: selected,
        onSelected: (_) => setState(() => _filter = value),
        selectedColor: AppColors.purple,
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  const _StatCard(
      {required this.icon,
      required this.color,
      required this.label,
      required this.value});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 8),
          Text(label,
              style: const TextStyle(
                  color: AppColors.textMuted, fontSize: 12.5)),
          Text(value,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final String label;
  final String value;
  const _BreakdownRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textMuted)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _TxTile extends StatelessWidget {
  final WalletTransaction tx;
  const _TxTile({required this.tx});

  @override
  Widget build(BuildContext context) {
    final date = tx.createdAt;
    final dateText = date == null
        ? ''
        : '${date.day}/${date.month}/${date.year} • ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: (tx.isCredit
                      ? AppColors.green
                      : AppColors.purpleBright)
                  .withOpacity(0.18),
              child: Icon(
                tx.isCredit ? Icons.arrow_downward : Icons.arrow_upward,
                color: tx.isCredit ? AppColors.green : AppColors.purpleBright,
                size: 19,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_titleBn(tx),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (dateText.isNotEmpty)
                    Text(dateText,
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            Text(
              '${tx.isCredit ? '+' : '−'} ${formatTaka(tx.amount.abs())}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: tx.isCredit ? AppColors.green : AppColors.pink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _titleBn(WalletTransaction tx) => switch (tx.type) {
        'welcome_bonus' => 'ওয়েলকাম বোনাস',
        'task_reward' => 'টাস্ক Reward',
        'referral_bonus' => 'রেফারেল বোনাস',
        'daily_bonus' => 'ডেইলি বোনাস',
        'withdrawal' => 'উইথড্র',
        _ => tx.title.isEmpty ? 'লেনদেন' : tx.title,
      };
}
