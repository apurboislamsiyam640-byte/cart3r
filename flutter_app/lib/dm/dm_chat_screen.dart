import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/support_message.dart';
import '../profile/public_profile_screen.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/image_picker_helper.dart';
import '../widgets/support_chat.dart';
import '../widgets/user_avatar.dart';
import 'dm_actions.dart';
import 'dm_api.dart';

/// 1-1 direct-message chat with another user (v1.3.0).
///
/// Reuses the support-chat bubbles/composer (photo send, long-press
/// delete of own messages, deleted placeholder). The header carries
/// audio/video call buttons and a Block/Unblock overflow menu. When
/// either side has blocked the other, a banner replaces the composer.
/// Messages poll every ~4s while the screen is open; fetching also
/// marks the thread read server-side.
///
/// [other] may be null when opened from a push tap (only the
/// conversation id is known) — the first fetch fills it in.
class DmChatScreen extends StatefulWidget {
  final String conversationId;
  final DmUser? other;
  final bool blockedByMe;
  final bool blockedMe;

  const DmChatScreen({
    super.key,
    required this.conversationId,
    this.other,
    this.blockedByMe = false,
    this.blockedMe = false,
  });

  @override
  State<DmChatScreen> createState() => _DmChatScreenState();
}

class _DmChatScreenState extends State<DmChatScreen> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<DmMessage> _messages = const [];
  DmUser? _other;
  bool _blockedByMe = false;
  bool _blockedMe = false;
  bool _loading = true;
  bool _sending = false;
  bool _picking = false;
  bool _blockBusy = false;
  String? _pendingImage;
  String? _error;
  Timer? _pollTimer;

  /// Whether the list is scrolled to (near) the bottom — new polled
  /// messages only auto-scroll then, so reading history is undisturbed.
  bool _atBottom = true;

  DmApi get _api => DmApi(context.read<ApiService>());
  bool get _isBlocked => _blockedByMe || _blockedMe;

  @override
  void initState() {
    super.initState();
    _other = widget.other;
    _blockedByMe = widget.blockedByMe;
    _blockedMe = widget.blockedMe;
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      _atBottom =
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 120;
    });
    _load();
    _pollTimer =
        Timer.periodic(const Duration(seconds: 4), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final thread = await _api.messages(widget.conversationId);
      if (!mounted) return;
      final hadNew = thread.messages.length != _messages.length ||
          (thread.messages.isNotEmpty &&
              _messages.isNotEmpty &&
              thread.messages.last.id != _messages.last.id);
      setState(() {
        _messages = thread.messages;
        if (thread.other != null && thread.other!.id.isNotEmpty) {
          _other = thread.other;
        }
        _blockedByMe = thread.blockedByMe;
        _blockedMe = thread.blockedMe;
        _loading = false;
        _error = null;
      });
      if (!silent || (hadNew && _atBottom)) _scrollToBottom();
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
    if ((text.isEmpty && _pendingImage == null) || _sending || _isBlocked) {
      return;
    }
    final lang = context.read<LanguageController>();
    setState(() => _sending = true);
    try {
      final saved = await _api.sendMessage(
        widget.conversationId,
        text: text,
        imageData: _pendingImage,
      );
      if (!mounted) return;
      setState(() {
        if (saved.id.isNotEmpty && !_messages.any((m) => m.id == saved.id)) {
          _messages = [..._messages, saved];
        }
        _input.clear();
        _pendingImage = null;
        _sending = false;
      });
      if (saved.id.isEmpty) {
        await _load();
      } else {
        _scrollToBottom();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showMessage(context, dmErrorMessage(e, lang), error: true);
      // A 403 here means the block state changed under us — refresh so
      // the banner/composer reflect reality.
      if (e is ApiException && e.statusCode == 403) _load(silent: true);
    }
  }

  Future<void> _deleteMessage(DmMessage m) async {
    final lang = context.read<LanguageController>();
    try {
      await _api.deleteMessage(m.id);
      if (mounted) {
        setState(() {
          _messages = [
            for (final x in _messages)
              if (x.id == m.id)
                x.copyWith(isDeleted: true, text: '', clearImage: true)
              else
                x,
          ];
        });
      }
    } catch (e) {
      if (mounted) showMessage(context, dmErrorMessage(e, lang), error: true);
    }
  }

  Future<void> _toggleBlock() async {
    final other = _other;
    if (other == null || other.id.isEmpty || _blockBusy) return;
    final lang = context.read<LanguageController>();
    final name = other.name.isNotEmpty ? other.name : lang.t('ইউজার', 'User');
    if (!_blockedByMe) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.navyCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(lang.t('$name-কে ব্লক করবেন?', 'Block $name?')),
          content: Text(lang.t(
            'ব্লক করলে এই ইউজার আপনাকে মেসেজ বা কল করতে পারবেন না, আর আপনিও তাকে মেসেজ বা কল করতে পারবেন না। পরে যেকোনো সময় আনব্লক করা যাবে।',
            'Once blocked, this user cannot message or call you, and you cannot message or call them. You can unblock at any time.',
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(lang.t('না', 'No'))),
            ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(lang.t('ব্লক করুন', 'Block'))),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _blockBusy = true);
    try {
      if (_blockedByMe) {
        await _api.unblock(other.id);
      } else {
        await _api.block(other.id);
      }
      if (!mounted) return;
      setState(() {
        _blockedByMe = !_blockedByMe;
        _blockBusy = false;
      });
      showMessage(
        context,
        _blockedByMe
            ? lang.t('$name-কে ব্লক করা হয়েছে।', '$name has been blocked.')
            : lang.t(
                '$name-কে আনব্লক করা হয়েছে।', '$name has been unblocked.'),
      );
      _load(silent: true);
    } catch (e) {
      if (mounted) {
        setState(() => _blockBusy = false);
        showMessage(context, dmErrorMessage(e, lang), error: true);
      }
    }
  }

  void _call({required bool video}) {
    final other = _other;
    final lang = context.read<LanguageController>();
    if (other == null || other.id.isEmpty) return;
    if (_isBlocked) {
      showMessage(
        context,
        lang.t('এই ইউজারকে এখন কল করা যাচ্ছে না (ব্লক করা আছে)।',
            'You cannot call this user right now (blocked).'),
        error: true,
      );
      return;
    }
    startUserCall(
      context,
      userId: other.id,
      peerName: other.name.isNotEmpty ? other.name : lang.t('ইউজার', 'User'),
      video: video,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    final other = _other;
    final name = (other?.name.isNotEmpty ?? false)
        ? other!.name
        : lang.t('মেসেজ', 'Messages');
    return GradientScaffold(
      appBar: AppBar(
        titleSpacing: 0,
        // Header (avatar + name) tap -> the other user's public profile.
        title: InkWell(
          onTap: (other == null || other.id.isEmpty)
              ? null
              : () => openPublicProfile(context,
                  userId: other.id,
                  initialName: other.name,
                  initialUserNo: other.userNo,
                  initialAvatarData: other.avatarData),
          borderRadius: BorderRadius.circular(12),
          child: Row(
            children: [
              UserAvatar(
                  name: other?.name ?? '',
                  avatarData: other?.avatarData,
                  radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800),
                        overflow: TextOverflow.ellipsis),
                    if (other?.userNo != null)
                      Text('User ID: #${other!.userNo}',
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_outlined),
            tooltip: lang.t('অডিও কল', 'Audio call'),
            onPressed: () => _call(video: false),
          ),
          IconButton(
            icon: const Icon(Icons.videocam_outlined),
            tooltip: lang.t('ভিডিও কল', 'Video call'),
            onPressed: () => _call(video: true),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            color: AppColors.navyCard,
            onSelected: (value) {
              if (value == 'block') _toggleBlock();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: 'block',
                enabled: !_blockBusy && (other?.id.isNotEmpty ?? false),
                child: Row(
                  children: [
                    Icon(
                        _blockedByMe
                            ? Icons.lock_open_outlined
                            : Icons.block_outlined,
                        size: 19,
                        color:
                            _blockedByMe ? AppColors.green : AppColors.danger),
                    const SizedBox(width: 10),
                    Text(_blockedByMe
                        ? lang.t('আনব্লক করুন', 'Unblock')
                        : lang.t('ব্লক করুন', 'Block')),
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
                          ? EmptyState(
                              icon: Icons.chat_bubble_outline,
                              message: lang.t(
                                  'এখনো কোনো মেসেজ নেই। প্রথম মেসেজটি পাঠান!',
                                  'No messages yet. Send the first one!'),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                controller: _scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: _messages.length,
                                itemBuilder: (context, i) {
                                  final m = _messages[i];
                                  final own =
                                      myId != null && m.senderId == myId;
                                  return FadeSlideIn(
                                    key: ValueKey('dm-msg-${m.id}'),
                                    child: SupportMessageBubble(
                                      message: SupportMessage(
                                        id: m.id,
                                        sender: own ? 'user' : 'admin',
                                        message: m.text,
                                        imageData: m.imageData,
                                        isDeleted: m.isDeleted,
                                        createdAt: m.createdAt,
                                      ),
                                      own: own,
                                      deleteForEveryone: true,
                                      onDelete:
                                          own ? () => _deleteMessage(m) : null,
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
            if (_isBlocked)
              _blockedBanner(lang)
            else
              SupportComposer(
                controller: _input,
                sending: _sending,
                onSend: _send,
                hint: lang.t('মেসেজ লিখুন…', 'Type a message…'),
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

  Widget _blockedBanner(LanguageController lang) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.navyCard.withOpacity(0.9),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block_outlined,
                  size: 18, color: AppColors.danger),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _blockedByMe
                      ? lang.t(
                          'আপনি এই ইউজারকে ব্লক করেছেন। মেসেজ পাঠাতে আনব্লক করুন।',
                          'You blocked this user. Unblock to send messages.')
                      : lang.t('এই ইউজারকে এখন মেসেজ পাঠানো যাচ্ছে না।',
                          'You cannot message this user right now.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 13.5),
                ),
              ),
            ],
          ),
          if (_blockedByMe) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _blockBusy ? null : _toggleBlock,
              icon: const Icon(Icons.lock_open_outlined, size: 18),
              label: Text(lang.t('আনব্লক করুন', 'Unblock')),
            ),
          ],
        ],
      ),
    );
  }
}
