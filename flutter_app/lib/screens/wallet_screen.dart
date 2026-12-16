import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/wallet_model.dart';
import '../models/withdrawal_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/shimmer_cards.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'withdraw_screen.dart';

/// Brand colours for the payment-method tiles (white tiles, like the
/// design sample's My Wallet screen).
Color methodBrandColor(WithdrawMethod method) => switch (method) {
      WithdrawMethod.bkash => const Color(0xFFE2136E),
      WithdrawMethod.nagad => const Color(0xFFEE4023),
      WithdrawMethod.rocket => const Color(0xFF8C3494),
    };

String methodShortName(WithdrawMethod method) => switch (method) {
      WithdrawMethod.bkash => 'bKash',
      WithdrawMethod.nagad => 'Nagad',
      WithdrawMethod.rocket => 'Rocket',
    };

/// White payment-method tile with the brand wordmark as styled text
/// (no external logo images), as in the sample. [selected] adds the
/// neon blue→purple border.
class MethodTile extends StatelessWidget {
  final WithdrawMethod method;
  final bool selected;
  final VoidCallback? onTap;

  const MethodTile({
    super.key,
    required this.method,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = methodBrandColor(method);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: selected
                  ? Border.all(color: AppColors.electricBlue, width: 2.2)
                  : null,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppColors.purple.withOpacity(0.55),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              methodShortName(method),
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(methodShortName(method),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textMuted)),
        ],
      ),
    );
  }
}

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
    } catch (_) {
      // Non-API failure (e.g. a malformed payload failing to parse):
      // the spinner must still exit, landing on the retryable error view.
      if (mounted) {
        setState(() {
          _error = context.read<LanguageController>().t(
              'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
              'Something went wrong. Please try again.');
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final w = _wallet;
    final filtered = _transactions.where((t) {
      if (_filter == 'earned') return t.isCredit;
      if (_filter == 'withdrawn') return t.type == 'withdrawal';
      return true;
    }).toList();

    final content = SafeArea(
      child: _loading
          ? const ShimmerCards()
          : _error != null
              ? EmptyState(
                  icon: Icons.cloud_off, message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: () async { AdRefresh.bump(); await _load(); },
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      Row(
                        children: [
                          if (widget.standalone)
                            IconButton(
                              icon: const Icon(Icons.arrow_back),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          Expanded(
                            child: Text(
                              lang.t('আমার ওয়ালেট', 'My Wallet'),
                              textAlign: widget.standalone
                                  ? TextAlign.left
                                  : TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ),
                          Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.07),
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.16)),
                            ),
                            child: IconButton(
                                onPressed: _load,
                                icon: const Icon(Icons.history)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FadeSlideIn(
                        child: GlassCard(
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
                            TweenAnimationBuilder<double>(
                              tween: Tween(end: w?.totalBalance ?? 0),
                              duration: const Duration(milliseconds: 800),
                              curve: Curves.easeOut,
                              builder: (context, value, _) => Text(
                                  formatTaka(value),
                                  style: const TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w900)),
                            ),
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
                      ),
                      const SizedBox(height: 14),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 80),
                        child: Row(
                        children: [
                          Expanded(
                            child: _StatCard(
                              icon: Icons.arrow_upward,
                              color: AppColors.green,
                              label: lang.t('মোট তোলা হয়েছে', 'Withdrawn'),
                              value: formatTaka(w?.totalWithdrawn ?? 0),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _StatCard(
                              icon: Icons.schedule,
                              color: AppColors.orange,
                              label: lang.t('পেন্ডিং', 'Pending'),
                              value: formatTaka(w?.pendingBalance ?? 0),
                            ),
                          ),
                        ],
                      ),
                      ),
                      const SizedBox(height: 14),
                      FadeSlideIn(
                        delay: const Duration(milliseconds: 160),
                        child: GlassCard(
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
                      ),
                      const SizedBox(height: 18),
                      Text(lang.t('উইথড্র মাধ্যম', 'Withdraw Method'),
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0;
                              i < WithdrawMethod.values.length;
                              i++) ...[
                            if (i > 0) const SizedBox(width: 12),
                            Expanded(
                              child: MethodTile(
                                method: WithdrawMethod.values[i],
                                onTap: () => Navigator.of(context)
                                    .push(MaterialPageRoute(
                                        builder: (_) =>
                                            const WithdrawScreen()))
                                    .then((_) => _load()),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      GradientButton(
                        label: lang.t('এখনই উইথড্র করুন', 'Withdraw Now'),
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
                      // Visible banner ad slot (Admin Panel → Ads) at the
                      // very bottom of the wallet. Renders nothing when
                      // ads are off/unset.
                      const AdSlotBanner(slot: 'wallet', topSpacing: 8),
                    ],
                  ),
                ),
    );

    if (!widget.standalone) return content;
    return GradientScaffold(body: content);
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
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withOpacity(0.18),
              border: Border.all(color: color.withOpacity(0.55)),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 9),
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
            IconTile(
              icon: _iconFor(tx),
              color: tx.isCredit ? AppColors.green : AppColors.purpleBright,
              size: 42,
              iconSize: 20,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${tx.isCredit ? '+' : '−'} ${formatTaka(tx.amount.abs())}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: tx.isCredit ? AppColors.green : AppColors.pink,
                  ),
                ),
                const SizedBox(height: 5),
                StatusPill(label: _statusBn(tx.status), color: _statusColor(tx.status)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _titleBn(WalletTransaction tx) => switch (tx.type) {
        'welcome_bonus' => 'ওয়েলকাম বোনাস',
        'task_reward' => 'টাস্ক রিওয়ার্ড',
        'referral_bonus' => 'রেফারেল বোনাস',
        'daily_bonus' => 'ডেইলি বোনাস',
        'withdrawal' => 'উইথড্র',
        _ => tx.title.isEmpty ? 'লেনদেন' : tx.title,
      };

  IconData _iconFor(WalletTransaction tx) => switch (tx.type) {
        'welcome_bonus' => Icons.card_giftcard,
        'task_reward' => Icons.description,
        'referral_bonus' => Icons.group,
        'daily_bonus' => Icons.card_giftcard,
        'withdrawal' => Icons.arrow_upward,
        _ => tx.isCredit ? Icons.arrow_downward : Icons.arrow_upward,
      };

  String _statusBn(String status) => switch (status) {
        'paid' => 'Paid',
        'approved' => 'অনুমোদিত',
        'completed' => 'সম্পন্ন',
        'pending' => 'Pending',
        'rejected' => 'বাতিল',
        _ => status,
      };

  Color _statusColor(String status) => switch (status) {
        'paid' || 'approved' || 'completed' => AppColors.green,
        'rejected' => AppColors.danger,
        _ => AppColors.orange,
      };
}
