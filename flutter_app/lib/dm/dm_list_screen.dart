import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../live/live_api.dart';
import '../profile/public_profile_screen.dart';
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

/// Messenger (v1.3.6): the dedicated bottom-tab home for people —
/// segments Chats / Friends / Requests / Calls.
///
/// * Chats: conversation list with unread badges (as before).
/// * Friends: accepted friends (message / audio / video call / remove),
///   plus people search to send a friend request. The admin also sees
///   an all-users list here and can message/call anyone.
/// * Requests: incoming (accept/reject) and outgoing (cancel).
/// * Calls: 1-1 call history; tap a row to call back or message.
///
/// Search filters the current segment and (Chats/Friends) searches
/// people via GET /dm/users. Data refreshes on pull, on return from a
/// chat/call, and silently every ~15s. Each segment loads on its own,
/// so one failing endpoint never blanks the others.
class DmListScreen extends StatefulWidget {
  /// Segment to open on: 'chats' | 'friends' | 'requests' | 'calls'
  /// (push taps land on the exact segment).
  final String initialSegment;

  const DmListScreen({super.key, this.initialSegment = 'chats'});

  @override
  State<DmListScreen> createState() => _DmListScreenState();
}

class _DmListScreenState extends State<DmListScreen> {
  final TextEditingController _search = TextEditingController();
  String _segment = 'chats';

  List<DmConversation> _conversations = const [];
  DmFriendsData _friends = const DmFriendsData();
  List<CallHistoryEntry> _calls = const [];
  List<DmUser> _people = const [];

  /// Admin only: every user (empty-query search), for message/call anyone.
  List<DmUser> _allUsers = const [];

  bool _loading = true;
  bool _searching = false;
  String? _chatsError;
  String? _friendsError;
  String? _callsError;
  final Set<String> _busy = {};
  Timer? _pollTimer;
  Timer? _debounce;

  DmApi get _api => DmApi(context.read<ApiService>());
  String get _query => _search.text.trim();
  bool get _isAdmin => context.read<AuthProvider>().user?.isAdmin ?? false;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialSegment;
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
    final lang = context.read<LanguageController>();
    // Each segment independently: a friends/history failure (e.g. an
    // older server) must not hide the chats, and vice versa.
    Future<void> loadChats() async {
      try {
        final list = await _api.conversations();
        if (mounted) {
          setState(() {
            _conversations = list;
            _chatsError = null;
          });
        }
      } catch (e) {
        if (mounted && !silent) {
          setState(() => _chatsError = dmErrorMessage(e, lang));
        }
      }
    }

    Future<void> loadFriends() async {
      try {
        final data = await _api.friends();
        if (mounted) {
          setState(() {
            _friends = data;
            _friendsError = null;
          });
        }
      } catch (e) {
        if (mounted && !silent) {
          setState(() => _friendsError = dmErrorMessage(e, lang));
        }
      }
    }

    Future<void> loadCalls() async {
      try {
        final list = await LiveApi(context.read<ApiService>()).callHistory();
        if (mounted) {
          setState(() {
            _calls = list;
            _callsError = null;
          });
        }
      } catch (e) {
        if (mounted && !silent) {
          setState(() => _callsError = liveErrorMessage(e, lang));
        }
      }
    }

    Future<void> loadAllUsers() async {
      if (!_isAdmin) return;
      try {
        final users = await _api.searchUsers('');
        if (!mounted) return;
        final myId = context.read<AuthProvider>().user?.id;
        setState(() => _allUsers = users.where((u) => u.id != myId).toList());
      } catch (_) {
        // Search still works; the all-users list is a bonus.
      }
    }

    await Future.wait(
        [loadChats(), loadFriends(), loadCalls(), loadAllUsers()]);
    if (mounted && _loading) setState(() => _loading = false);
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

  bool _matchesQuery(String name, int? userNo) {
    final q = _query.toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        (userNo?.toString().contains(q) ?? false);
  }

  // ------------------------------------------------------------ actions
  Future<void> _runBusy(String key, Future<void> Function() action) async {
    if (_busy.contains(key)) return;
    setState(() => _busy.add(key));
    try {
      await action();
    } catch (e) {
      if (mounted) {
        showMessage(
            context, dmErrorMessage(e, context.read<LanguageController>()),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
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

  Future<void> _message(DmUser user) async {
    await openDmChat(context, user);
    if (mounted) _load(silent: true);
  }

  Future<void> _call(DmUser user, {required bool video}) async {
    final lang = context.read<LanguageController>();
    await startUserCall(
      context,
      userId: user.id,
      peerName: user.name.isNotEmpty ? user.name : lang.t('ইউজার', 'User'),
      video: video,
    );
    if (mounted) _load(silent: true);
  }

  Future<void> _sendRequest(DmUser user) async {
    final lang = context.read<LanguageController>();
    await _runBusy('add-${user.id}', () async {
      await _api.sendFriendRequest(user.id);
      if (mounted) {
        showMessage(
            context,
            lang.t('${user.name}-কে ফ্রেন্ড রিকোয়েস্ট পাঠানো হয়েছে।',
                'Friend request sent to ${user.name}.'));
      }
      await _load(silent: true);
    });
  }

  Future<void> _accept(DmFriendRequest r) async {
    final lang = context.read<LanguageController>();
    await _runBusy('req-${r.id}', () async {
      await _api.acceptFriendRequest(r.id);
      if (mounted) {
        showMessage(
            context,
            lang.t('${r.user.name} এখন আপনার বন্ধু।',
                '${r.user.name} is now your friend.'));
      }
      await _load(silent: true);
    });
  }

  Future<void> _reject(DmFriendRequest r, {required bool cancel}) async {
    final lang = context.read<LanguageController>();
    await _runBusy('req-${r.id}', () async {
      await _api.rejectFriendRequest(r.id);
      if (mounted) {
        showMessage(
            context,
            cancel
                ? lang.t('রিকোয়েস্ট বাতিল করা হয়েছে।', 'Request cancelled.')
                : lang.t('রিকোয়েস্ট বাতিল করা হয়েছে।', 'Request declined.'));
      }
      await _load(silent: true);
    });
  }

  Future<void> _removeFriend(DmUser user) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(lang.t('${user.name}-কে বন্ধু থেকে সরাবেন?',
            'Remove ${user.name} from friends?')),
        content: Text(lang.t(
            'আপনারা আর বন্ধু থাকবেন না। পরে আবার রিকোয়েস্ট পাঠানো যাবে।',
            'You will no longer be friends. A new request can be sent later.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(lang.t('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(lang.t('সরান', 'Remove'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBusy('friend-${user.id}', () async {
      await _api.removeFriend(user.id);
      await _load(silent: true);
    });
  }

  bool _isFriend(String userId) =>
      _friends.friends.any((f) => f.user.id == userId);
  bool _hasOutgoing(String userId) =>
      _friends.outgoing.any((r) => r.user.id == userId);
  DmFriendRequest? _incomingFrom(String userId) {
    for (final r in _friends.incoming) {
      if (r.user.id == userId) return r;
    }
    return null;
  }

  // --------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final unread = _conversations.fold<int>(0, (sum, c) => sum + c.unread);
    return GradientScaffold(
      appBar: AppBar(
        title: Text(lang.t('মেসেঞ্জার', 'Messenger')),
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: _segmentBar(lang, unread),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: lang.t('নাম বা User ID দিয়ে খুঁজুন…',
                      'Search by name or User ID…'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        children: switch (_segment) {
                          'friends' => _friendsChildren(lang),
                          'requests' => _requestsChildren(lang),
                          'calls' => _callsChildren(lang),
                          _ => _chatsChildren(lang),
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmentBar(LanguageController lang, int unread) {
    final items = <(String, IconData, String, int)>[
      ('chats', Icons.chat_bubble_outline, lang.t('চ্যাট', 'Chats'), unread),
      ('friends', Icons.people_outline, lang.t('বন্ধু', 'Friends'), 0),
      (
        'requests',
        Icons.person_add_outlined,
        lang.t('রিকোয়েস্ট', 'Requests'),
        _friends.incoming.length
      ),
      ('calls', Icons.call_outlined, lang.t('কল', 'Calls'), 0),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        children: [
          for (final (id, icon, label, badge) in items)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _segment = id),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    gradient: _segment == id ? AppColors.primaryGradient : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon,
                          size: 17,
                          color: _segment == id
                              ? Colors.white
                              : AppColors.textMuted),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _segment == id
                                    ? Colors.white
                                    : AppColors.textMuted)),
                      ),
                      if (badge > 0) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppColors.danger,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('$badge',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String label) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Text(label,
            style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: AppColors.textMuted)),
      );

  Widget _empty(IconData icon, String message) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: EmptyState(icon: icon, message: message),
      );

  /// People-search results (Chats + Friends segments).
  List<Widget> _peopleChildren(LanguageController lang) {
    if (_query.isEmpty) return const [];
    return [
      _sectionLabel(lang.t('মানুষ', 'People')),
      if (_searching)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_people.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(lang.t('কোনো ইউজার পাওয়া যায়নি।', 'No users found.'),
              style: const TextStyle(color: AppColors.textMuted)),
        )
      else
        for (final user in _people) _personTile(lang, user),
      const SizedBox(height: 8),
    ];
  }

  // -------------------------------------------------------------- chats
  List<Widget> _chatsChildren(LanguageController lang) {
    final myId = context.read<AuthProvider>().user?.id;
    final conversations = _conversations
        .where((c) => _matchesQuery(c.other.name, c.other.userNo))
        .toList();
    return [
      ..._peopleChildren(lang),
      if (_query.isNotEmpty) _sectionLabel(lang.t('কথোপকথন', 'Conversations')),
      if (_chatsError != null && _conversations.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyState(
              icon: Icons.cloud_off_outlined,
              message: _chatsError!,
              onRetry: _load),
        )
      else if (conversations.isEmpty)
        _empty(
          Icons.chat_bubble_outline,
          _query.isNotEmpty
              ? lang.t('এই নামে কোনো কথোপকথন নেই।', 'No conversations match.')
              : lang.t(
                  'এখনো কোনো মেসেজ নেই। উপরে নাম খুঁজে কারো সঙ্গে চ্যাট শুরু করুন।',
                  'No messages yet. Search a name above to start a chat.'),
        )
      else
        for (final (index, c) in conversations.indexed)
          FadeSlideIn(
            key: ValueKey('dm-conv-${c.id}'),
            delay: Duration(milliseconds: 40 * (index % 10)),
            child: _conversationTile(lang, c, myId),
          ),
    ];
  }

  // ------------------------------------------------------------ friends
  List<Widget> _friendsChildren(LanguageController lang) {
    final friends = _friends.friends
        .where((f) => _matchesQuery(f.user.name, f.user.userNo))
        .toList();
    final showAllUsers = _isAdmin && _query.isEmpty && _allUsers.isNotEmpty;
    return [
      ..._peopleChildren(lang),
      if (_friendsError != null && _friends.friends.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyState(
              icon: Icons.cloud_off_outlined,
              message: _friendsError!,
              onRetry: _load),
        )
      else ...[
        _sectionLabel(
            '${lang.t('আমার বন্ধু', 'My Friends')} (${_friends.friends.length})'),
        if (friends.isEmpty)
          _empty(
            Icons.people_outline,
            _query.isNotEmpty
                ? lang.t('এই নামে কোনো বন্ধু নেই।', 'No friends match.')
                : lang.t(
                    'এখনো কোনো বন্ধু নেই। উপরে নাম খুঁজে ফ্রেন্ড রিকোয়েস্ট পাঠান।',
                    'No friends yet. Search a name above and send a friend request.'),
          )
        else
          for (final (index, f) in friends.indexed)
            FadeSlideIn(
              key: ValueKey('dm-friend-${f.user.id}'),
              delay: Duration(milliseconds: 40 * (index % 10)),
              child: _friendTile(lang, f),
            ),
      ],
      if (showAllUsers) ...[
        const SizedBox(height: 10),
        _sectionLabel(lang.t('সব ইউজার (Admin) — মেসেজ/কল করুন',
            'All Users (Admin) — message/call anyone')),
        for (final user in _allUsers.take(100)) _personTile(lang, user),
      ],
    ];
  }

  // ----------------------------------------------------------- requests
  List<Widget> _requestsChildren(LanguageController lang) {
    final incoming = _friends.incoming
        .where((r) => _matchesQuery(r.user.name, r.user.userNo))
        .toList();
    final outgoing = _friends.outgoing
        .where((r) => _matchesQuery(r.user.name, r.user.userNo))
        .toList();
    if (_friendsError != null && incoming.isEmpty && outgoing.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyState(
              icon: Icons.cloud_off_outlined,
              message: _friendsError!,
              onRetry: _load),
        ),
      ];
    }
    return [
      _sectionLabel(
          '${lang.t('আসা রিকোয়েস্ট', 'Incoming Requests')} (${incoming.length})'),
      if (incoming.isEmpty)
        _empty(Icons.person_add_outlined,
            lang.t('কোনো নতুন রিকোয়েস্ট নেই।', 'No new requests.'))
      else
        for (final r in incoming) _requestTile(lang, r, incoming: true),
      const SizedBox(height: 10),
      _sectionLabel(
          '${lang.t('পাঠানো রিকোয়েস্ট', 'Sent Requests')} (${outgoing.length})'),
      if (outgoing.isEmpty)
        _empty(Icons.send_outlined,
            lang.t('পাঠানো কোনো রিকোয়েস্ট নেই।', 'No sent requests.'))
      else
        for (final r in outgoing) _requestTile(lang, r, incoming: false),
    ];
  }

  // -------------------------------------------------------------- calls
  List<Widget> _callsChildren(LanguageController lang) {
    final calls = _calls
        .where((c) => _matchesQuery(c.other.name, c.other.userNo))
        .toList();
    if (_callsError != null && _calls.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyState(
              icon: Icons.cloud_off_outlined,
              message: _callsError!,
              onRetry: _load),
        ),
      ];
    }
    if (calls.isEmpty) {
      return [
        _empty(
            Icons.call_outlined,
            _query.isNotEmpty
                ? lang.t('এই নামে কোনো কল নেই।', 'No calls match.')
                : lang.t('এখনো কোনো কল হয়নি।', 'No calls yet.')),
      ];
    }
    return [
      for (final (index, c) in calls.indexed)
        FadeSlideIn(
          key: ValueKey('dm-call-${c.id}'),
          delay: Duration(milliseconds: 40 * (index % 10)),
          child: _callTile(lang, c),
        ),
    ];
  }

  // -------------------------------------------------------------- tiles
  Widget _userHeader(LanguageController lang, DmUser user, {String? subtitle}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user.name.isNotEmpty ? user.name : lang.t('ইউজার', 'User'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text(
            subtitle ?? (user.userNo != null ? 'User ID: #${user.userNo}' : ''),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _actionIcon(
      IconData icon, Color color, String tooltip, VoidCallback? onTap) {
    return IconButton(
      icon: Icon(icon, color: color, size: 21),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
    );
  }

  void _openProfile(DmUser user) {
    if (user.id.isEmpty) return;
    openPublicProfile(context,
        userId: user.id,
        initialName: user.name,
        initialUserNo: user.userNo,
        initialAvatarData: user.avatarData);
  }

  /// Search / all-users row: message, call, video, add-friend state.
  Widget _personTile(LanguageController lang, DmUser user) {
    final friend = _isFriend(user.id);
    final outgoing = _hasOutgoing(user.id);
    final incoming = _incomingFrom(user.id);
    final busy = _busy.contains('add-${user.id}') ||
        (incoming != null && _busy.contains('req-${incoming.id}'));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: () => _openProfile(user),
        child: Row(
          children: [
            UserAvatar(
                name: user.name, avatarData: user.avatarData, radius: 22),
            const SizedBox(width: 12),
            _userHeader(lang, user),
            _actionIcon(Icons.chat_bubble_outline, AppColors.electricBlue,
                lang.t('মেসেজ', 'Message'), () => _message(user)),
            _actionIcon(
                Icons.call_outlined,
                AppColors.green,
                lang.t('অডিও কল', 'Audio call'),
                () => _call(user, video: false)),
            _actionIcon(
                Icons.videocam_outlined,
                AppColors.purpleBright,
                lang.t('ভিডিও কল', 'Video call'),
                () => _call(user, video: true)),
            if (friend)
              _actionIcon(Icons.how_to_reg, AppColors.green,
                  lang.t('বন্ধু', 'Friend'), null)
            else if (incoming != null)
              _actionIcon(
                  Icons.person_add_alt_1,
                  AppColors.orange,
                  lang.t('রিকোয়েস্ট গ্রহণ করুন', 'Accept request'),
                  busy ? null : () => _accept(incoming))
            else if (outgoing)
              _actionIcon(Icons.hourglass_top, AppColors.textMuted,
                  lang.t('রিকোয়েস্ট পাঠানো হয়েছে', 'Request sent'), null)
            else
              _actionIcon(
                  Icons.person_add_outlined,
                  AppColors.electricBlue,
                  lang.t('ফ্রেন্ড রিকোয়েস্ট পাঠান', 'Send friend request'),
                  busy ? null : () => _sendRequest(user)),
          ],
        ),
      ),
    );
  }

  Widget _friendTile(LanguageController lang, DmFriend f) {
    final user = f.user;
    final busy = _busy.contains('friend-${user.id}');
    final since = relativeTimeLabel(lang, f.since);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        onTap: () => _openProfile(user),
        child: Row(
          children: [
            UserAvatar(
                name: user.name, avatarData: user.avatarData, radius: 23),
            const SizedBox(width: 12),
            _userHeader(lang, user,
                subtitle: since.isEmpty
                    ? (user.userNo != null ? 'User ID: #${user.userNo}' : '')
                    : lang.t('বন্ধু • $since', 'Friends • $since')),
            _actionIcon(Icons.chat_bubble_outline, AppColors.electricBlue,
                lang.t('মেসেজ', 'Message'), () => _message(user)),
            _actionIcon(
                Icons.call_outlined,
                AppColors.green,
                lang.t('অডিও কল', 'Audio call'),
                () => _call(user, video: false)),
            _actionIcon(
                Icons.videocam_outlined,
                AppColors.purpleBright,
                lang.t('ভিডিও কল', 'Video call'),
                () => _call(user, video: true)),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, size: 20),
              color: AppColors.navyCard,
              onSelected: (v) {
                if (v == 'remove') _removeFriend(user);
                if (v == 'profile') _openProfile(user);
              },
              itemBuilder: (ctx) => [
                PopupMenuItem<String>(
                  value: 'profile',
                  child: Text(lang.t('প্রোফাইল দেখুন', 'View profile')),
                ),
                PopupMenuItem<String>(
                  value: 'remove',
                  enabled: !busy,
                  child: Text(lang.t('বন্ধু থেকে সরান', 'Remove friend'),
                      style: const TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _requestTile(LanguageController lang, DmFriendRequest r,
      {required bool incoming}) {
    final user = r.user;
    final busy = _busy.contains('req-${r.id}');
    final time = relativeTimeLabel(lang, r.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openProfile(user),
        child: Column(
          children: [
            Row(
              children: [
                UserAvatar(
                    name: user.name, avatarData: user.avatarData, radius: 23),
                const SizedBox(width: 12),
                _userHeader(lang, user,
                    subtitle: [
                      if (user.userNo != null) 'User ID: #${user.userNo}',
                      if (time.isNotEmpty) time,
                    ].join(' • ')),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (incoming) ...[
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : () => _accept(r),
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(lang.t('গ্রহণ করুন', 'Accept')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _reject(r, cancel: false),
                      icon: const Icon(Icons.close, size: 18),
                      label: Text(lang.t('বাতিল করুন', 'Decline')),
                    ),
                  ),
                ] else
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : () => _reject(r, cancel: true),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: Text(
                          lang.t('রিকোয়েস্ট বাতিল করুন', 'Cancel request')),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _durationLabel(int seconds) {
    final m = seconds ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _callTile(LanguageController lang, CallHistoryEntry c) {
    final user = DmUser(
        id: c.other.id,
        name: c.other.name,
        userNo: c.other.userNo,
        avatarData: c.other.avatarData);
    final missed =
        !c.isOutgoing && (c.status == 'missed' || c.status == 'declined');
    final statusLabel = switch (c.status) {
      'missed' => lang.t('মিসড কল', 'Missed'),
      'declined' => lang.t('কল নেওয়া হয়নি', 'Declined'),
      'cancelled' || 'canceled' => lang.t('বাতিল', 'Cancelled'),
      'ringing' => lang.t('রিং হচ্ছে', 'Ringing'),
      _ => c.wasAnswered
          ? lang.t('কথা হয়েছে', 'Answered')
          : lang.t('কল শেষ', 'Ended'),
    };
    final directionLabel = c.isOutgoing
        ? lang.t('আপনি কল করেছেন', 'Outgoing')
        : lang.t('আপনাকে কল করেছেন', 'Incoming');
    final time = relativeTimeLabel(lang, c.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        onTap: () => _callOptions(lang, user, c.video),
        child: Row(
          children: [
            UserAvatar(
                name: user.name, avatarData: user.avatarData, radius: 23),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      user.name.isNotEmpty
                          ? user.name
                          : lang.t('ইউজার', 'User'),
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: missed ? AppColors.danger : null),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        missed
                            ? Icons.call_missed
                            : c.isOutgoing
                                ? Icons.call_made
                                : Icons.call_received,
                        size: 15,
                        color: missed ? AppColors.danger : AppColors.green,
                      ),
                      const SizedBox(width: 5),
                      Icon(
                          c.video
                              ? Icons.videocam_outlined
                              : Icons.call_outlined,
                          size: 15,
                          color: AppColors.textMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          [
                            directionLabel,
                            statusLabel,
                            if (c.durationSec > 0)
                              _durationLabel(c.durationSec),
                            if (time.isNotEmpty) time,
                          ].join(' • '),
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _actionIcon(Icons.chat_bubble_outline, AppColors.electricBlue,
                lang.t('মেসেজ', 'Message'), () => _message(user)),
            _actionIcon(
                c.video ? Icons.videocam_outlined : Icons.call_outlined,
                AppColors.green,
                lang.t('আবার কল করুন', 'Call back'),
                () => _call(user, video: c.video)),
          ],
        ),
      ),
    );
  }

  void _callOptions(LanguageController lang, DmUser user, bool video) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.navyCard,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  UserAvatar(
                      name: user.name, avatarData: user.avatarData, radius: 22),
                  const SizedBox(width: 12),
                  _userHeader(lang, user),
                ],
              ),
              const SizedBox(height: 14),
              ListTile(
                leading:
                    const Icon(Icons.call_outlined, color: AppColors.green),
                title: Text(lang.t('অডিও কল করুন', 'Audio call')),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _call(user, video: false);
                },
              ),
              ListTile(
                leading: Icon(Icons.videocam_outlined,
                    color: AppColors.purpleBright),
                title: Text(lang.t('ভিডিও কল করুন', 'Video call')),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _call(user, video: true);
                },
              ),
              ListTile(
                leading: Icon(Icons.chat_bubble_outline,
                    color: AppColors.electricBlue),
                title: Text(lang.t('মেসেজ পাঠান', 'Send message')),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _message(user);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(lang.t('প্রোফাইল দেখুন', 'View profile')),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openProfile(user);
                },
              ),
            ],
          ),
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
      preview =
          lang.t('মেসেজটি সবার জন্য ডিলিট করা হয়েছে', 'Deleted for everyone');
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
                                  : FontWeight.w700,
                              fontSize: 15),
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
