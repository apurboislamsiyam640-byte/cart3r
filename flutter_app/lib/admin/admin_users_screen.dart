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

  @override
  Widget build(BuildContext context) {
    final filtered = _users.where((u) {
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
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  labelText: 'নাম / Gmail / নম্বর দিয়ে খুঁজুন',
                  prefixIcon: Icon(Icons.search),
                ),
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
                                              CircleAvatar(
                                                backgroundColor: AppColors
                                                    .purple
                                                    .withOpacity(0.25),
                                                child: Text(u.name.isNotEmpty
                                                    ? u.name
                                                        .trim()[0]
                                                        .toUpperCase()
                                                    : '?'),
                                              ),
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
                                                        '${u.email}\n${u.whatsapp}',
                                                        style: const TextStyle(
                                                            color: AppColors
                                                                .textMuted,
                                                            fontSize: 12.5)),
                                                  ],
                                                ),
                                              ),
                                              StatusPill(
                                                label: u.isSuspended
                                                    ? 'Ban করা'
                                                    : 'সক্রিয়',
                                                color: u.isSuspended
                                                    ? AppColors.danger
                                                    : AppColors.green,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'কোড: ${u.referralCode} • টাস্ক: ${u.totalTasks} • আয়: ${formatTaka(u.totalEarnings)}',
                                            style: const TextStyle(
                                                color: AppColors.textMuted,
                                                fontSize: 12.5),
                                          ),
                                          const SizedBox(height: 8),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: OutlinedButton.icon(
                                              onPressed: () => _toggleBan(u),
                                              icon: Icon(
                                                u.isSuspended
                                                    ? Icons.restore
                                                    : Icons.block,
                                                size: 17,
                                                color: u.isSuspended
                                                    ? AppColors.green
                                                    : AppColors.danger,
                                              ),
                                              label: Text(
                                                u.isSuspended
                                                    ? 'Restore করুন'
                                                    : 'Ban করুন',
                                                style: TextStyle(
                                                    color: u.isSuspended
                                                        ? AppColors.green
                                                        : AppColors.danger),
                                              ),
                                            ),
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
