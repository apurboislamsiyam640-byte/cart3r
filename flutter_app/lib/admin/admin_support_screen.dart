import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/support_message.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/support_chat.dart';

/// Admin support inbox: one row per user who has contacted support, with
/// the last message and an unread badge. Tapping a row opens the thread
/// (which also marks the user's messages as read on the server).
class AdminSupportScreen extends StatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  State<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<AdminSupportScreen> {
  List<SupportConversation> _conversations = const [];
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
      final list = await context.read<ApiService>().adminSupportConversations();
      if (mounted) {
        setState(() {
          _conversations = list;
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
    return GradientScaffold(
      appBar: AppBar(title: const Text('সাপোর্ট মেসেজ')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off_outlined,
                    message: _error!,
                    onRetry: _load,
                  )
                : _conversations.isEmpty
                    ? const EmptyState(
                        icon: Icons.support_agent_outlined,
                        message: 'এখনো কোনো সাপোর্ট মেসেজ আসেনি।',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _conversations.length,
                          itemBuilder: (context, i) =>
                              _ConversationTile(_conversations[i], _load),
                        ),
                      ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  final SupportConversation conversation;
  final Future<void> Function() onBack;

  const _ConversationTile(this.conversation, this.onBack);

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final name = c.userName.isNotEmpty ? c.userName : 'User';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => AdminSupportThreadScreen(
              userId: c.userId,
              userName: name,
              userNo: c.userNo,
            ),
          ));
          await onBack();
        },
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppColors.purple.withOpacity(0.25),
              child: Text(
                name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'U',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(supportTimeLabel(c.lastMessageAt),
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 11.5)),
                    ],
                  ),
                  if (c.userNo != null)
                    Text('User ID: #${c.userNo}',
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.lastSender == 'admin'
                              ? 'আপনি: ${c.lastMessage}'
                              : c.lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.unreadCount > 0
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: c.unreadCount > 0
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (c.unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: const BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius:
                                BorderRadius.all(Radius.circular(999)),
                          ),
                          child: Text('${c.unreadCount}',
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Admin view of one support thread, with a reply box. Sending a reply
/// also creates an in-app notification for the user (server-side).
class AdminSupportThreadScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final int? userNo;

  const AdminSupportThreadScreen({
    super.key,
    required this.userId,
    required this.userName,
    this.userNo,
  });

  @override
  State<AdminSupportThreadScreen> createState() =>
      _AdminSupportThreadScreenState();
}

class _AdminSupportThreadScreenState extends State<AdminSupportThreadScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<SupportMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final thread =
          await context.read<ApiService>().adminSupportThread(widget.userId);
      if (mounted) {
        setState(() {
          _messages = thread;
          _loading = false;
          _error = null;
        });
        _scrollToBottom();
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

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<ApiService>().adminSupportReply(widget.userId, text);
      if (mounted) {
        _input.clear();
        setState(() => _sending = false);
        await _load();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.userName,
                style: const TextStyle(fontSize: 17),
                overflow: TextOverflow.ellipsis),
            if (widget.userNo != null)
              Text('User ID: #${widget.userNo}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'রিফ্রেশ',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          onRetry: _load,
                        )
                      : _messages.isEmpty
                          ? const EmptyState(
                              icon: Icons.support_agent_outlined,
                              message: 'এই ইউজারের কোনো মেসেজ নেই।',
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                controller: _scroll,
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: _messages.length,
                                itemBuilder: (context, i) => SupportMessageBubble(
                                  message: _messages[i],
                                  own: _messages[i].isFromAdmin,
                                ),
                              ),
                            ),
            ),
            SupportComposer(
              controller: _input,
              sending: _sending,
              onSend: _send,
              hint: 'উত্তর লিখুন…',
            ),
          ],
        ),
      ),
    );
  }
}
