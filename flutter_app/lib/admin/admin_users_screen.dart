import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: user list with details, Ban (suspend) / Restore.
/// All changes happen on the server; the app only displays them.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<AppUser> _users = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _filter = 'all'; // all | active | banned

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
      final users = await context.read<ApiService>().adminUsers();
      if (mounted) {
        setState(() {
          _users = users;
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

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
            gradient: selected ? AppColors.primaryGradient : null,
            color: selected ? null : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: selected
                    ? Colors.transparent
                    : Colors.white.withOpacity(0.18)),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textMuted)),
        ),
      ),
    );
  }

  Future<void> _toggleBan(AppUser user) async {
    try {
      await context.read<ApiService>().adminSetUserSuspended(
            user.id,
            suspend: !user.isSuspended,
          );
      if (mounted) {
        showMessage(
            context,
            user.isSuspended
                ? 'ইউজার ফিরিয়ে আনা হয়েছে।'
                : 'ইউজার Ban (স্থগিত) করা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  void _showDetails(AppUser u) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(u.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (u.userNo != null) _detailRow('ইউজার আইডি', '#${u.userNo}'),
            _detailRow('Gmail', u.email),
            _detailRow('WhatsApp', u.whatsapp),
            if (u.createdAt != null)
              _detailRow('যোগদানের তারিখ',
                  '${u.createdAt!.day}/${u.createdAt!.month}/${u.createdAt!.year}'),
            _detailRow('রেফারেল কোড', u.referralCode),
            _detailRow('সম্পন্ন টাস্ক', '${u.totalTasks}'),
            _detailRow('মোট আয়', formatTaka(u.totalEarnings)),
            _detailRow('সফলতার হার', '${u.successRate.toStringAsFixed(0)}%'),
            _detailRow('অবস্থা', u.isSuspended ? 'ব্যান করা' : 'সক্রিয়'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('বন্ধ করুন')),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(label,
                style: const TextStyle(color: AppColors.textMuted)),
          ),
          Expanded(
              child: Text(value,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _users.where((u) {
      if (_filter == 'active' && u.isSuspended) return false;
      if (_filter == 'banned' && !u.isSuspended) return false;
      final q = _query.toLowerCase();
      return q.isEmpty ||
          u.name.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          u.whatsapp.contains(q);
    }).toList();

    return GradientScaffold(
      appBar: AppBar(title: const Text('ইউজার ম্যানেজমেন্ট')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'নাম, Gmail বা নম্বর দিয়ে খুঁজুন',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _chip('সব ইউজার', _filter == 'all',
                      () => setState(() => _filter = 'all')),
                  _chip('সক্রিয়', _filter == 'active',
                      () => setState(() => _filter = 'active')),
                  _chip('ব্যান করা', _filter == 'banned',
                      () => setState(() => _filter = 'banned')),
                ],
              ),
            ),
            if (!_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('মোট ইউজার: ${_users.length}',
                      style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off,
                          message: _error!,
                          onRetry: _load)
                      : filtered.isEmpty
                          ? const EmptyState(
                              icon: Icons.group_off_outlined,
                              message: 'কোনো ইউজার পাওয়া যায়নি।')
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                itemCount: filtered.length,
                                itemBuilder: (context, i) {
                                  final u = filtered[i];
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: GlassCard(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              _InitialAvatar(name: u.name),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(u.name,
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight
                                                                    .w700)),
                                                    Text(
                                                        '${u.userNo != null ? 'User ID: #${u.userNo} • ' : ''}কোড: ${u.referralCode}',
                                                        style: const TextStyle(
                                                            color: AppColors
                                                                .textMuted,
                                                            fontSize: 12.5)),
                                                  ],
                                                ),
                                              ),
                                              StatusPill(
                                                label: u.isSuspended
                                                    ? 'ব্যান করা'
                                                    : 'সক্রিয়',
                                                color: u.isSuspended
                                                    ? AppColors.danger
                                                    : AppColors.green,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            '${u.email} • ${u.whatsapp}\nটাস্ক: ${u.totalTasks} • মোট আয়: ${formatTaka(u.totalEarnings)}'
                                            '${u.createdAt != null ? '\nযোগদান: ${u.createdAt!.day}/${u.createdAt!.month}/${u.createdAt!.year}' : ''}',
                                            style: const TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 12.5,
                                                height: 1.45),
                                          ),
                                          const SizedBox(height: 10),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            children: [
                                              if (!u.isSuspended)
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _toggleBan(u),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    side: const BorderSide(
                                                        color:
                                                            AppColors.danger),
                                                  ),
                                                  icon: const Icon(Icons.block,
                                                      size: 16,
                                                      color: AppColors.danger),
                                                  label: const Text('Ban',
                                                      style: TextStyle(
                                                          color: AppColors
                                                              .danger)),
                                                )
                                              else
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _toggleBan(u),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    side: const BorderSide(
                                                        color: AppColors.green),
                                                  ),
                                                  icon: const Icon(Icons.restore,
                                                      size: 16,
                                                      color: AppColors.green),
                                                  label: const Text('Restore',
                                                      style: TextStyle(
                                                          color:
                                                              AppColors.green)),
                                                ),
                                              const SizedBox(width: 8),
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    _showDetails(u),
                                                icon: const Icon(
                                                    Icons.visibility_outlined,
                                                    size: 16),
                                                label: const Text('View'),
                                              ),
                                            ],
                                          ),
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

/// Gradient circle avatar with the user's initials, as in the sample's
/// User Management rows. The gradient varies by name so rows are easy
/// to tell apart.
class _InitialAvatar extends StatelessWidget {
  final String name;
  const _InitialAvatar({required this.name});

  static const _palettes = <List<Color>>[
    [Color(0xFF2563EB), Color(0xFF7C3AED)],
    [Color(0xFFDB2777), Color(0xFF7C3AED)],
    [Color(0xFF0D9488), Color(0xFF2563EB)],
    [Color(0xFFEA580C), Color(0xFFDB2777)],
    [Color(0xFF7C3AED), Color(0xFF2563EB)],
  ];

  String get _initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final palette = _palettes[name.hashCode.abs() % _palettes.length];
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: palette,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(_initials,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
    );
  }
}
