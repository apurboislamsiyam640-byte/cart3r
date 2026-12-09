import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: referrals. Tab 1 is the leaderboard — who referred how many
/// people, how many were approved, and how much they earned. Tab 2 is the
/// review queue for referrals the server held back (e.g. same-device
/// sign-ups): Approve pays the referral bonus, Reject pays nothing.
class AdminReferralsScreen extends StatelessWidget {
  const AdminReferralsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: GradientScaffold(
        appBar: AppBar(
          title: const Text('রেফারেল'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'রেফার লিস্ট'),
              Tab(text: 'পেন্ডিং রিভিউ'),
            ],
          ),
        ),
        body: const SafeArea(
          child: TabBarView(
            children: [
              _ReferralSummaryTab(),
              _ReferralPendingTab(),
            ],
          ),
        ),
      ),
    );
  }
}

String _str(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null && v.toString().trim().isNotEmpty) return v.toString();
  }
  return '';
}

int _int(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v is num) return v.toInt();
    if (v != null) {
      final p = int.tryParse(v.toString());
      if (p != null) return p;
    }
  }
  return 0;
}

String _date(dynamic v) {
  if (v == null) return '';
  final d = DateTime.tryParse(v.toString());
  if (d == null) return '';
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year}';
}

// ------------------------------------------------------------ leaderboard
class _ReferralSummaryTab extends StatefulWidget {
  const _ReferralSummaryTab();

  @override
  State<_ReferralSummaryTab> createState() => _ReferralSummaryTabState();
}

class _ReferralSummaryTabState extends State<_ReferralSummaryTab> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  String? _error;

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
      final items = await context.read<ApiService>().adminReferralSummary();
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

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
          icon: Icons.cloud_off, message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const EmptyState(
          icon: Icons.share_outlined,
          message: 'এখনো কেউ রেফার করেনি।');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _items.length,
        itemBuilder: (context, i) {
          final r = _items[i];
          final name = _str(r, ['name']);
          final userNo = r['userNo'] ?? r['user_no'];
          final whatsapp = _str(r, ['whatsappNumber', 'whatsapp_number']);
          final total = _int(r, ['totalCount', 'total_count']);
          final approved = _int(r, ['approvedCount', 'approved_count']);
          final pending = _int(r, ['pendingCount', 'pending_count']);
          final rejected = _int(r, ['rejectedCount', 'rejected_count']);
          final earnedPaisa = _int(r, ['earnedPaisa', 'earned_paisa']);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.primaryGradient,
                        ),
                        alignment: Alignment.center,
                        child: Text('${i + 1}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name.isEmpty ? 'ইউজার' : name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              [
                                if (userNo != null) 'User ID: #$userNo',
                                if (whatsapp.isNotEmpty) whatsapp,
                              ].join(' • '),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      Text(formatTaka(earnedPaisa / 100),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.green)),
                    ],
                  ),
                  const SizedBox(height: 9),
                  Text(
                    'মোট রেফার: $total • Approve: $approved • পেন্ডিং: $pending'
                    '${rejected > 0 ? ' • Reject: $rejected' : ''}'
                    ' • মোট আয়: ${formatTaka(earnedPaisa / 100)}',
                    style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                        height: 1.45),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------ review queue
class _ReferralPendingTab extends StatefulWidget {
  const _ReferralPendingTab();

  @override
  State<_ReferralPendingTab> createState() => _ReferralPendingTabState();
}

class _ReferralPendingTabState extends State<_ReferralPendingTab> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  String? _error;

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
      final items = await context.read<ApiService>().adminReferralsPending();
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

  Future<void> _decide(Map<String, dynamic> r, bool approve) async {
    final referrer = _str(r, ['referrerName', 'referrer_name']);
    final referred = _str(r, ['referredName', 'referred_name']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(approve ? 'রেফারেল Approve করবেন?' : 'রেফারেল Reject করবেন?'),
        content: Text(
          '${referrer.isEmpty ? 'রেফারার' : referrer} → ${referred.isEmpty ? 'নতুন ইউজার' : referred}\n\n'
          '${approve ? 'Approve করলে রেফার বোনাস রেফারারের ওয়ালেটে যোগ হবে।' : 'Reject করলে কোনো বোনাস দেওয়া হবে না।'}',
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
      final api = context.read<ApiService>();
      if (approve) {
        await api.adminApproveReferral(r['id'].toString());
      } else {
        await api.adminRejectReferral(r['id'].toString());
      }
      if (mounted) {
        showMessage(context,
            approve ? 'রেফারেল Approve করা হয়েছে।' : 'রেফারেল Reject করা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return EmptyState(
          icon: Icons.cloud_off, message: _error!, onRetry: _load);
    }
    if (_items.isEmpty) {
      return const EmptyState(
          icon: Icons.how_to_reg_outlined,
          message: 'রিভিউর জন্য কোনো পেন্ডিং রেফারেল নেই।');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _items.length,
        itemBuilder: (context, i) {
          final r = _items[i];
          final referrer = _str(r, ['referrerName', 'referrer_name']);
          final referrerNo = r['referrerUserNo'] ?? r['referrer_user_no'];
          final referred = _str(r, ['referredName', 'referred_name']);
          final referredNo = r['referredUserNo'] ?? r['referred_user_no'];
          final referredWhatsapp =
              _str(r, ['referredWhatsapp', 'referred_whatsapp']);
          final when = _date(r['created_at']);
          final deviceFlag = r['device_match_flag'] == true;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.primaryGradient,
                        ),
                        alignment: Alignment.center,
                        child: Text('${i + 1}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 13.5)),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          '${referrer.isEmpty ? 'রেফারার' : referrer}'
                          '${referrerNo != null ? ' (#$referrerNo)' : ''}'
                          ' → '
                          '${referred.isEmpty ? 'নতুন ইউজার' : referred}'
                          '${referredNo != null ? ' (#$referredNo)' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const StatusPill(label: 'পেন্ডিং', color: AppColors.orange),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (referredWhatsapp.isNotEmpty)
                        'নতুন ইউজারের WhatsApp: $referredWhatsapp',
                      if (when.isNotEmpty) 'তারিখ: $when',
                    ].join(' • '),
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
                  ),
                  if (deviceFlag) ...[
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            size: 15, color: AppColors.orange),
                        SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'একই ডিভাইস থেকে অ্যাকাউন্ট খোলা হয়েছে — যাচাই করে সিদ্ধান্ত নিন।',
                            style: TextStyle(
                                color: AppColors.orange, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: AppColors.successGradient,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ElevatedButton.icon(
                            onPressed: () => _decide(r, true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                            ),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('Approve'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _decide(r, false),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.danger),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.close,
                              size: 18, color: AppColors.danger),
                          label: const Text('Reject',
                              style: TextStyle(color: AppColors.danger)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
