import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/relative_time.dart';
import '../widgets/user_avatar.dart';
import 'dm_actions.dart';
import 'dm_api.dart';
import 'dm_chat_screen.dart';

/// Direct Messages inbox (v1.3.0): conversation list with unread
/// badges, plus a search field that filters conversations and searches
/// people (GET /dm/users) to start a new chat. Refreshes on return
/// from a chat, on pull-to-refresh, and silently every ~15s.
class DmListScreen extends StatefulWidget {
  const DmListScreen({super.key});

  @override
  State<DmListScreen> createState() => _DmListScreenState();
}

class _DmListScreenState extends State<DmListScreen> {
  final TextEditingController _search = TextEditingController();
  List<DmConversation> _conversations = const [];
  List<DmUser> _people = const [];
  bool _loading = true;
  bool _searching = false;
  String? _error;
  Timer? _pollTimer;
  Timer? _debounce;

  DmApi get _api => DmApi(context.read<ApiService>());
  String get _query => _search.text.trim();

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final list = await _api.conversations();
      if (mounted) {
        setState(() {
          _conversations = list;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        final lang = context.read<LanguageController>();
        setState(() {
          _error = dmErrorMessage(e, lang);
          _loading = false;
        });
      }
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    final query = _query;
    if (query.isEmpty) {
      setState(() {
        _people = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final users = await _api.searchUsers(query);
        if (!mounted || _query != query) return;
        final myId = context.read<AuthProvider>().user?.id;
        setState(() {
          _people = users.where((u) => u.id != myId).toList();
          _searching = false;
        });
      } catch (_) {
        if (mounted && _query == query) {
          setState(() {
            _people = const [];
            _searching = false;
          });
        }
      }
    });
  }

  List<DmConversation> get _filtered {
    final q = _query.toLowerCase();
    if (q.isEmpty) return _conversations;
    return _conversations.where((c) {
      return c.other.name.toLowerCase().contains(q) ||
          (c.other.userNo?.toString().contains(q) ?? false);
    }).toList();
  }

  Future<void> _openConversation(DmConversation c) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DmChatScreen(
          conversationId: c.id,
          other: c.other,
          blockedByMe: c.blockedByMe,
          blockedMe: c.blockedMe,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _openPerson(DmUser user) async {
    await openDmChat(context, user);
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    final conversations = _filtered;
    final searching = _query.isNotEmpty;
    return GradientScaffold(
      appBar: AppBar(
        title: Text(lang.t('মেসেজ', 'Messages')),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            color: AppColors.navyCard,
            onSelected: (value) {
              if (value == 'blocked') {
                Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const BlockedUsersScreen()));
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: 'blocked',
                child: Row(
                  children: [
                    const Icon(Icons.block_outlined,
                        size: 19, color: AppColors.danger),
                    const SizedBox(width: 10),
                    Text(lang.t('ব্লক করা ইউজার', 'Blocked users')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: lang.t('নাম বা User ID দিয়ে খুঁজুন…',
                      'Search by name or User ID…'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: searching
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide:
                        BorderSide(color: Colors.white.withOpacity(0.14)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide:
                        BorderSide(color: Colors.white.withOpacity(0.14)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: AppColors.electricBlue),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null && _conversations.isEmpty
                      ? EmptyState(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          onRetry: _load,
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            children: [
                              if (searching) ...[
                                _sectionLabel(lang.t('মানুষ', 'People')),
                                if (_searching)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 16),
                                    child: Center(
                                        child: CircularProgressIndicator()),
                                  )
                                else if (_people.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 10),
                                    child: Text(
                                      lang.t('কোনো ইউজার পাওয়া যায়নি।',
                                          'No users found.'),
                                      style: const TextStyle(
                                          color: AppColors.textMuted),
                                    ),
                                  )
                                else
                                  for (final user in _people)
                                    _personTile(lang, user),
                                const SizedBox(height: 10),
                                _sectionLabel(
                                    lang.t('কথোপকথন', 'Conversations')),
                              ],
                              if (conversations.isEmpty)
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 36),
                                  child: EmptyState(
                                    icon: Icons.chat_bubble_outline,
                                    message: searching
                                        ? lang.t('এই নামে কোনো কথোপকথন নেই।',
                                            'No conversations match.')
                                        : lang.t(
                                            'এখনো কোনো মেসেজ নেই। উপরে নাম খুঁজে কারো সঙ্গে চ্যাট শুরু করুন, অথবা ফিডে কারো নামে ট্যাপ করুন।',
                                            'No messages yet. Search a name above to start a chat, or tap someone\'s name in the Feed.'),
                                  ),
                                )
                              else
                                for (final (index, c) in conversations.indexed)
                                  FadeSlideIn(
                                    key: ValueKey('dm-conv-${c.id}'),
                                    delay: Duration(
                                        milliseconds: 40 * (index % 10)),
                                    child: _conversationTile(lang, c, myId),
                                  ),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(label,
            style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.textMuted)),
      );

  Widget _personTile(LanguageController lang, DmUser user) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openPerson(user),
        child: Row(
          children: [
            UserAvatar(
                name: user.name, avatarData: user.avatarData, radius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      user.name.isNotEmpty
                          ? user.name
                          : lang.t('ইউজার', 'User'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis),
                  if (user.userNo != null)
                    Text('User ID: #${user.userNo}',
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.chat_bubble_outline,
                color: AppColors.electricBlue, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _conversationTile(
      LanguageController lang, DmConversation c, String? myId) {
    final last = c.lastMessage;
    final String preview;
    if (last == null) {
      preview = lang.t('চ্যাট শুরু করুন', 'Start chatting');
    } else if (last.isDeleted) {
      preview = lang.t('মেসেজটি ডিলিট করা হয়েছে', 'This message was deleted');
    } else if (last.text.isNotEmpty) {
      preview = last.text;
    } else if (last.hasImage) {
      preview = lang.t('📷 ছবি পাঠিয়েছেন', '📷 Sent a photo');
    } else {
      preview = '';
    }
    final mine = last != null && myId != null && last.senderId == myId;
    final time = relativeTimeLabel(lang, last?.createdAt ?? c.updatedAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openConversation(c),
        borderColor:
            c.unread > 0 ? AppColors.electricBlue.withOpacity(0.5) : null,
        child: Row(
          children: [
            UserAvatar(
                name: c.other.name, avatarData: c.other.avatarData, radius: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.other.name.isNotEmpty
                              ? c.other.name
                              : lang.t('ইউজার', 'User'),
                          style: TextStyle(
                              fontWeight: c.unread > 0
                                  ? FontWeight.w900
                                  : FontWeight.w700),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (c.isBlocked) ...[
                        const Icon(Icons.block_outlined,
                            size: 15, color: AppColors.danger),
                        const SizedBox(width: 6),
                      ],
                      if (time.isNotEmpty)
                        Text(time,
                            style: const TextStyle(
                                color: AppColors.textMuted, fontSize: 11.5)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          mine ? '${lang.t('আপনি', 'You')}: $preview' : preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.unread > 0
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontWeight: c.unread > 0
                                ? FontWeight.w700
                                : FontWeight.w400,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      if (c.unread > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            gradient: AppColors.primaryGradient,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('${c.unread}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800)),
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

/// Users I have blocked, with one-tap Unblock (GET /dm/blocked).
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  List<DmUser> _users = const [];
  bool _loading = true;
  String? _error;
  String? _busyId;

  DmApi get _api => DmApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final users = await _api.blockedUsers();
      if (mounted) {
        setState(() {
          _users = users;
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

  Future<void> _unblock(DmUser user) async {
    final lang = context.read<LanguageController>();
    setState(() => _busyId = user.id);
    try {
      await _api.unblock(user.id);
      if (!mounted) return;
      setState(() {
        _users = _users.where((u) => u.id != user.id).toList();
        _busyId = null;
      });
      showMessage(
          context,
          lang.t('${user.name}-কে আনব্লক করা হয়েছে।',
              '${user.name} has been unblocked.'));
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showMessage(context, dmErrorMessage(e, lang), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('ব্লক করা ইউজার', 'Blocked users'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off_outlined,
                    message: _error!,
                    onRetry: _load,
                  )
                : _users.isEmpty
                    ? EmptyState(
                        icon: Icons.block_outlined,
                        message: lang.t('আপনি কাউকে ব্লক করেননি।',
                            'You have not blocked anyone.'),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final user in _users)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: GlassCard(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 12),
                                  child: Row(
                                    children: [
                                      UserAvatar(
                                          name: user.name,
                                          avatarData: user.avatarData,
                                          radius: 22),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                user.name.isNotEmpty
                                                    ? user.name
                                                    : lang.t('ইউজার', 'User'),
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w700),
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            if (user.userNo != null)
                                              Text('User ID: #${user.userNo}',
                                                  style: const TextStyle(
                                                      color:
                                                          AppColors.textMuted,
                                                      fontSize: 12)),
                                          ],
                                        ),
                                      ),
                                      OutlinedButton(
                                        onPressed: _busyId == user.id
                                            ? null
                                            : () => _unblock(user),
                                        child:
                                            Text(lang.t('আনব্লক', 'Unblock')),
                                      ),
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
}
