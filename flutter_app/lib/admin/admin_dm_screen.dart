import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../dm/dm_api.dart';
import '../l10n/app_strings.dart';
import '../models/support_message.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/relative_time.dart';
import '../widgets/support_chat.dart';
import '../widgets/user_avatar.dart';

/// Admin moderation for user-to-user Direct Messages (v1.3.0):
/// list every conversation (both names, message count, last
/// activity), open one read-only, or delete a whole conversation.
/// Simple by design — no replying as a user from here.
class AdminDmScreen extends StatefulWidget {
  const AdminDmScreen({super.key});

  @override
  State<AdminDmScreen> createState() => _AdminDmScreenState();
}

class _AdminDmScreenState extends State<AdminDmScreen> {
  List<AdminDmConversation> _conversations = const [];
  bool _loading = true;
  String? _error;

  DmApi get _api => DmApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _api.adminConversations();
      if (mounted) {
        setState(() {
          _conversations = list;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<LanguageController>();
        setState(() {
          _error = dmErrorMessage(e, lang);
          _loading = false;
        });
      }
    }
  }

  Future<void> _deleteConversation(AdminDmConversation c) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('কথোপকথন মুছবেন?', 'Delete this conversation?')),
        content: Text(lang.t(
          '${c.title} — এই কথোপকথনের সব মেসেজ মুছে যাবে। এটি ফেরানো যাবে না।',
          '${c.title} — all messages in this conversation will be deleted. This cannot be undone.',
        )),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(lang.t('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(lang.t('মুছে ফেলুন', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.adminDeleteConversation(c.id);
      if (mounted) {
        setState(() {
          _conversations = _conversations.where((x) => x.id != c.id).toList();
        });
        showMessage(context,
            lang.t('কথোপকথন মুছে ফেলা হয়েছে।', 'Conversation deleted.'));
      }
    } catch (e) {
      if (mounted) showMessage(context, dmErrorMessage(e, lang), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: const Text('Direct Messages')),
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
                    ? EmptyState(
                        icon: Icons.forum_outlined,
                        message: lang.t(
                            'এখনো কোনো কথোপকথন নেই।', 'No conversations yet.'),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final c in _conversations)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: GlassCard(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 12),
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => AdminDmThreadScreen(
                                            conversation: c),
                                      ),
                                    );
                                    if (mounted) _load();
                                  },
                                  child: Row(
                                    children: [
                                      _participantAvatars(c),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(c.title,
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700),
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            const SizedBox(height: 2),
                                            Text(
                                              [
                                                if (c.messageCount != null)
                                                  lang.t(
                                                      '${c.messageCount}টি মেসেজ',
                                                      '${c.messageCount} messages'),
                                                if (c.updatedAt != null)
                                                  relativeTimeLabel(
                                                      lang, c.updatedAt),
                                              ].join(' • '),
                                              style: const TextStyle(
                                                  color: AppColors.textMuted,
                                                  fontSize: 12.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            color: AppColors.danger, size: 21),
                                        tooltip: lang.t('কথোপকথন মুছুন',
                                            'Delete conversation'),
                                        onPressed: () => _deleteConversation(c),
                                      ),
                                      const Icon(Icons.chevron_right,
                                          color: AppColors.textMuted),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
      ),
    );
  }

  Widget _participantAvatars(AdminDmConversation c) {
    final first = c.participants.isNotEmpty ? c.participants.first : null;
    final second = c.participants.length > 1 ? c.participants[1] : null;
    if (second == null) {
      return UserAvatar(
          name: first?.name ?? '', avatarData: first?.avatarData, radius: 22);
    }
    return SizedBox(
      width: 58,
      height: 44,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: UserAvatar(
                name: first?.name ?? '',
                avatarData: first?.avatarData,
                radius: 20),
          ),
          Positioned(
            right: 0,
            child: UserAvatar(
                name: second.name, avatarData: second.avatarData, radius: 20),
          ),
        ],
      ),
    );
  }
}

/// Read-only view of one conversation for moderation.
class AdminDmThreadScreen extends StatefulWidget {
  final AdminDmConversation conversation;
  const AdminDmThreadScreen({super.key, required this.conversation});

  @override
  State<AdminDmThreadScreen> createState() => _AdminDmThreadScreenState();
}

class _AdminDmThreadScreenState extends State<AdminDmThreadScreen> {
  AdminDmThread? _thread;
  bool _loading = true;
  String? _error;

  DmApi get _api => DmApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final thread = await _api.adminMessages(widget.conversation.id);
      if (mounted) {
        setState(() {
          _thread = thread;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        final lang = context.read<LanguageController>();
        setState(() {
          _error = dmErrorMessage(e, lang);
          _loading = false;
        });
      }
    }
  }

  String _senderLabel(DmMessage m, LanguageController lang) {
    if (m.senderName != null && m.senderName!.isNotEmpty) {
      return m.senderName!;
    }
    final participants = [
      ...widget.conversation.participants,
      ...?_thread?.participants,
    ];
    for (final p in participants) {
      if (p.id.isNotEmpty && p.id == m.senderId && p.name.isNotEmpty) {
        return p.name;
      }
    }
    return lang.t('ইউজার', 'User');
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final messages = _thread?.messages ?? const <DmMessage>[];
    // One side per participant: the first-seen sender sits left.
    final firstSenderId = messages.isNotEmpty ? messages.first.senderId : null;
    return GradientScaffold(
      appBar: AppBar(
        title: Text(widget.conversation.title, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off_outlined,
                    message: _error!,
                    onRetry: _load,
                  )
                : messages.isEmpty
                    ? EmptyState(
                        icon: Icons.forum_outlined,
                        message: lang.t('এই কথোপকথনে কোনো মেসেজ নেই।',
                            'No messages in this conversation.'),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          itemCount: messages.length,
                          itemBuilder: (context, i) {
                            final m = messages[i];
                            final right = m.senderId != firstSenderId;
                            return Column(
                              crossAxisAlignment: right
                                  ? CrossAxisAlignment.end
                                  : CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: EdgeInsets.only(
                                      left: right ? 0 : 6,
                                      right: right ? 6 : 0,
                                      bottom: 3),
                                  child: Text(_senderLabel(m, lang),
                                      style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700)),
                                ),
                                SupportMessageBubble(
                                  message: SupportMessage(
                                    id: m.id,
                                    sender: right ? 'user' : 'admin',
                                    message: m.text,
                                    imageData: m.imageData,
                                    isDeleted: m.isDeleted,
                                    createdAt: m.createdAt,
                                  ),
                                  own: right,
                                ),
                              ],
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}
