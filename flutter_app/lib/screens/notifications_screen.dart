import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/app_notification.dart';
import '../services/api_service.dart';
import '../services/telegram_alerts.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// In-app notification inbox. This is the v1 notification channel
/// (no Firebase): announcements and events the server records for the user.
/// Admin sends announcements from the Admin Panel.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _items = const [];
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
      final items = await context.read<ApiService>().notifications();
      TelegramAlerts.syncNotifications(items);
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
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('নোটিফিকেশন', 'Notifications'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off, message: _error!, onRetry: _load)
                : _items.isEmpty
                    ? EmptyState(
                        icon: Icons.notifications_off_outlined,
                        message: lang.t('এখনো কোনো নোটিফিকেশন নেই।',
                            'You have no notifications yet.'))
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _items.length,
                          itemBuilder: (context, i) {
                            final n = _items[i];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: GlassCard(
                                onTap: () async {
                                  if (n.isRead) return;
                                  try {
                                    await context
                                        .read<ApiService>()
                                        .markNotificationRead(n.id);
                                  } catch (_) {}
                                  _load();
                                },
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(_iconFor(n.type),
                                        color: AppColors.electricBlue),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(n.title,
                                              style: TextStyle(
                                                fontWeight: n.isRead
                                                    ? FontWeight.w500
                                                    : FontWeight.w800,
                                              )),
                                          const SizedBox(height: 3),
                                          Text(n.body,
                                              style: const TextStyle(
                                                  color:
                                                      AppColors.textMuted)),
                                        ],
                                      ),
                                    ),
                                    if (!n.isRead)
                                      Container(
                                        width: 9,
                                        height: 9,
                                        decoration: BoxDecoration(
                                          color: AppColors.purpleBright,
                                          shape: BoxShape.circle,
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
    );
  }

  IconData _iconFor(String type) => switch (type) {
        'welcome_bonus' => Icons.celebration,
        'new_task' => Icons.assignment,
        'task_approved' => Icons.verified,
        'task_rejected' => Icons.cancel_outlined,
        'referral_bonus' => Icons.group_add,
        'withdrawal_approved' => Icons.payments,
        'withdrawal_rejected' => Icons.money_off,
        _ => Icons.campaign_outlined,
      };
}
