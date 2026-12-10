import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/support_message.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/image_picker_helper.dart';
import '../widgets/relative_time.dart';
import '../widgets/support_chat.dart';
import '../widgets/user_avatar.dart';

/// Admin support messenger: EVERY registered user in one Messenger-style
/// list (new registrations appear automatically), newest activity first,
/// with search, last-message preview, unread badge and a "নতুন/New"
/// badge for users who registered within 24 hours. Tapping a row opens
/// the thread (which also marks the user's messages as read).
class AdminSupportScreen extends StatefulWidget {
  const AdminSupportScreen({super.key});

  @override
  State<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<AdminSupportScreen> {
  List<SupportUser> _users = const [];
  String _query = '';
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
      final list = await context.read<ApiService>().adminSupportUsers();
      if (mounted) {
        setState(() {
          _users = list;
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

  List<SupportUser> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _users;
    return _users.where((u) {
      return u.name.toLowerCase().contains(q) ||
          (u.userNo?.toString().contains(q) ?? false) ||
          u.whatsapp.contains(q) ||
          u.gmail.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final users = _filtered;
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('সাপোর্ট মেসেঞ্জার', 'Support Messenger'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: lang.t('নাম, User ID বা WhatsApp দিয়ে খুঁজুন…',
                      'Search by name, User ID or WhatsApp…'),
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          onRetry: _load,
                        )
                      : users.isEmpty
                          ? EmptyState(
                              icon: Icons.support_agent_outlined,
                              message: _query.trim().isEmpty
                                  ? lang.t('এখনো কোনো ইউজার নেই।',
                                      'No users yet.')
                                  : lang.t(
                                      'এই নামে/নম্বরে কোনো ইউজার পাওয়া যায়নি।',
                                      'No user found for this search.'),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: users.length,
                                itemBuilder: (context, i) =>
                                    _SupportUserTile(users[i], _load),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportUserTile extends StatelessWidget {
  final SupportUser user;
  final Future<void> Function() onBack;

  const _SupportUserTile(this.user, this.onBack);

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final u = user;
    final name = u.name.isNotEmpty ? u.name : lang.t('ইউজার', 'User');
    final previewText = (u.lastMessagePreview ?? '').trim().isEmpty &&
            u.lastMessageHasImage
        ? lang.t('ছবি পাঠিয়েছে', 'Sent a photo')
        : (u.lastMessagePreview ?? '');
    final preview = !u.hasMessaged
        ? lang.t('এখনো মেসেজ করেনি — চাপ দিয়ে কথা শুরু করুন',
            'No messages yet — tap to start chatting')
        : (u.lastSender == 'admin'
            ? '${lang.t('আপনি', 'You')}: $previewText'
            : previewText);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => AdminSupportThreadScreen(
              userId: u.id,
              userName: name,
              userNo: u.userNo,
            ),
          ));
          await onBack();
        },
        child: Row(
          children: [
            UserAvatar(name: name, avatarData: u.avatarData, radius: 22),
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
                      if (u.isNew) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.green.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: AppColors.green.withOpacity(0.55)),
                          ),
                          child: Text(lang.t('নতুন', 'New'),
                              style: const TextStyle(
                                  color: AppColors.green,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        u.hasMessaged
                            ? relativeTimeLabel(lang, u.lastMessageAt)
                            : relativeTimeLabel(lang, u.createdAt),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                  if (u.userNo != null)
                    Text('User ID: #${u.userNo}',
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: u.unreadCount > 0
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: u.unreadCount > 0
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (u.unreadCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius:
                                const BorderRadius.all(Radius.circular(999)),
                          ),
                          child: Text('${u.unreadCount}',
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
  bool _picking = false;
  String? _pendingImage;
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

  Future<void> _deleteMessage(SupportMessage m) async {
    try {
      await context.read<ApiService>().adminDeleteSupportMessage(m.id);
      if (mounted) {
        setState(() {
          _messages = [
            for (final x in _messages)
              if (x.id == m.id)
                SupportMessage(
                    id: x.id,
                    sender: x.sender,
                    message: '',
                    isDeleted: true,
                    createdAt: x.createdAt)
              else
                x,
          ];
        });
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) setState(() => _pendingImage = data);
    } on FormatException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t('ছবি বেছে নেওয়া যায়নি। আবার চেষ্টা করুন।',
                'Could not pick the photo. Please try again.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if ((text.isEmpty && _pendingImage == null) || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<ApiService>().adminSupportReply(widget.userId, text,
          imageData: _pendingImage);
      if (mounted) {
        _input.clear();
        setState(() {
          _pendingImage = null;
          _sending = false;
        });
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
                                itemBuilder: (context, i) {
                                  final m = _messages[i];
                                  return SupportMessageBubble(
                                    message: m,
                                    own: m.isFromAdmin,
                                    onDelete: () => _deleteMessage(m),
                                  );
                                },
                              ),
                            ),
            ),
            SupportComposer(
              controller: _input,
              sending: _sending,
              onSend: _send,
              hint: 'উত্তর লিখুন…',
              onPickImage: _pickImage,
              pickingImage: _picking,
              pendingImageData: _pendingImage,
              onRemoveImage: () => setState(() => _pendingImage = null),
            ),
          ],
        ),
      ),
    );
  }
}
