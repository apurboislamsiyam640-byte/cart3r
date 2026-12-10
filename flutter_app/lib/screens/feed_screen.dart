import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/feed_post.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/image_picker_helper.dart';
import '../widgets/relative_time.dart';
import '../widgets/user_avatar.dart';
import 'feed_stories.dart';

/// Community Feed: a separate Facebook-like section where users post
/// their work opinions / experiences (text and/or one photo), like and
/// comment. The server enforces the daily post limit and posting bans;
/// this screen just mirrors server state (no fake/demo content).
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _composerText = TextEditingController();
  final _scroll = ScrollController();
  List<FeedPost> _posts = const [];
  List<StoryGroup> _storyGroups = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _posting = false;
  bool _picking = false;
  String? _composerImageData;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _composerText.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients || _loadingMore || !_hasMore) return;
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    _loadStories();
    try {
      final list = await context.read<ApiService>().feed();
      if (mounted) {
        setState(() {
          _posts = list;
          _hasMore = list.length >= 20;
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
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = context.read<LanguageController>().t(
              'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
              'Something went wrong. Please try again.');
          _loading = false;
        });
      }
    }
  }

  /// Stories load independently: a failure here never blocks the feed.
  Future<void> _loadStories() async {
    try {
      final groups = await context.read<ApiService>().feedStories();
      if (mounted) setState(() => _storyGroups = groups);
    } catch (_) {}
  }

  Future<void> _loadMore() async {
    if (_posts.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final more =
          await context.read<ApiService>().feed(before: _posts.last.createdAt);
      if (mounted) {
        setState(() {
          _posts = [..._posts, ...more];
          _hasMore = more.length >= 20;
          _loadingMore = false;
        });
      }
    } catch (_) {
      // Load-more failure is silent: pull-to-refresh still works, and the
      // next scroll near the bottom retries.
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) {
        setState(() => _composerImageData = data);
      }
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

  Future<void> _submitPost() async {
    final lang = context.read<LanguageController>();
    final text = _composerText.text.trim();
    if (text.isEmpty && _composerImageData == null) {
      showMessage(
          context,
          lang.t('পোস্টে কিছু লিখুন অথবা একটি ছবি যোগ করুন।',
              'Write something or add a photo to your post.'),
          error: true);
      return;
    }
    setState(() => _posting = true);
    try {
      final post = await context
          .read<ApiService>()
          .createFeedPost(text: text, imageData: _composerImageData);
      if (!mounted) return;
      setState(() {
        _posts = [post, ..._posts];
        _composerText.clear();
        _composerImageData = null;
        _posting = false;
      });
      showMessage(context, lang.t('পোস্ট করা হয়েছে!', 'Your post is live!'));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _posting = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  Future<void> _toggleLike(FeedPost post) async {
    // Optimistic flip, then reconcile with the server's answer.
    final optimistic = post.copyWith(
      likedByMe: !post.likedByMe,
      likeCount: post.likeCount + (post.likedByMe ? -1 : 1),
    );
    setState(() {
      _posts = [for (final p in _posts) p.id == post.id ? optimistic : p];
    });
    try {
      final result = await context.read<ApiService>().toggleFeedLike(post.id);
      if (mounted) {
        setState(() {
          _posts = [
            for (final p in _posts)
              p.id == post.id
                  ? p.copyWith(
                      likedByMe: result.liked, likeCount: result.likeCount)
                  : p
          ];
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _posts = [for (final p in _posts) p.id == post.id ? post : p];
        });
        showMessage(context, e.message, error: true);
      }
    }
  }

  Future<void> _deletePost(FeedPost post) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('পোস্ট মুছবেন?', 'Delete this post?')),
        content:
            Text(lang.t('এই পোস্টটি মুছে যাবে।', 'This post will be deleted.')),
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
      await context.read<ApiService>().deleteFeedPost(post.id);
      if (mounted) {
        setState(() {
          _posts = _posts.where((p) => p.id != post.id).toList();
        });
        showMessage(
            context, lang.t('পোস্ট মুছে ফেলা হয়েছে।', 'Post deleted.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _openComments(FeedPost post) async {
    final newCount = await Navigator.of(context).push<int>(
        MaterialPageRoute(builder: (_) => FeedCommentsScreen(post: post)));
    if (newCount != null && mounted) {
      setState(() {
        _posts = [
          for (final p in _posts)
            p.id == post.id ? p.copyWith(commentCount: newCount) : p
        ];
      });
    }
  }

  Widget _composer(LanguageController lang) {
    final user = context.watch<AuthProvider>().user;
    final previewBytes = _composerImageData == null
        ? null
        : () {
            try {
              return base64Decode(_composerImageData!);
            } catch (_) {
              return null;
            }
          }();
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UserAvatar(
                  name: user?.name ?? '',
                  avatarData: user?.avatarData,
                  radius: 20),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _composerText,
                  maxLines: 3,
                  minLines: 1,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    hintText: lang.t('আপনার কাজের মতামত বা অভিজ্ঞতা লিখুন…',
                        'Share your work opinion or experience…'),
                    counterText: '',
                  ),
                ),
              ),
            ],
          ),
          if (previewBytes != null) ...[
            const SizedBox(height: 10),
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(previewBytes,
                      width: double.infinity, height: 180, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: InkWell(
                    onTap: () => setState(() => _composerImageData = null),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close,
                          size: 18, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _picking ? null : _pickImage,
                icon: _picking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.photo_outlined, size: 18),
                label: Text(lang.t('ছবি', 'Photo')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GradientButton(
                  label: lang.t('পোস্ট করুন', 'Post'),
                  icon: Icons.send_outlined,
                  loading: _posting,
                  onPressed: _posting ? null : _submitPost,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          children: [
            Row(
              children: [
                IconTile(
                    icon: Icons.dynamic_feed,
                    color: AppColors.purpleBright,
                    size: 40,
                    iconSize: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lang.t('কমিউনিটি ফিড', 'Community Feed'),
                          style: const TextStyle(
                              fontSize: 19, fontWeight: FontWeight.w800)),
                      Text(
                          lang.t(
                              'সবার কাজের মতামত ও অভিজ্ঞতা দেখুন, নিজেরটাও শেয়ার করুন',
                              'See everyone\'s work opinions and share yours'),
                          style: const TextStyle(
                              color: AppColors.textMuted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            StoryCirclesRow(groups: _storyGroups, onChanged: _loadStories),
            const SizedBox(height: 8),
            _composer(lang),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              EmptyState(
                  icon: Icons.cloud_off, message: _error!, onRetry: _load)
            else if (_posts.isEmpty)
              EmptyState(
                icon: Icons.dynamic_feed_outlined,
                message: lang.t(
                    'এখনো কোনো পোস্ট নেই। প্রথম পোস্টটি আপনিই করুন!',
                    'No posts yet. Be the first to post!'),
              )
            else ...[
              for (final (index, post) in _posts.indexed) ...[
                FadeSlideIn(
                  key: ValueKey('feed-post-${post.id}'),
                  delay: Duration(milliseconds: 40 * (index % 10)),
                  child: _FeedPostCard(
                    post: post,
                    isMine: myId != null && post.author.id == myId,
                    onLike: () => _toggleLike(post),
                    onComment: () => _openComments(post),
                    onDelete: () => _deletePost(post),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_loadingMore)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One feed post card: author row, text, optional photo, Like/Comment row.
class _FeedPostCard extends StatelessWidget {
  final FeedPost post;
  final bool isMine;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onDelete;

  const _FeedPostCard({
    required this.post,
    required this.isMine,
    required this.onLike,
    required this.onComment,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final bytes = post.imageBytes;
    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                  name: post.author.name,
                  avatarData: post.author.avatarData,
                  radius: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      post.author.name.isNotEmpty
                          ? post.author.name
                          : lang.t('ইউজার', 'User'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        if (post.author.userNo != null)
                          'User ID: #${post.author.userNo}',
                        relativeTimeLabel(lang, post.createdAt),
                      ].join(' • '),
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (isMine)
                IconButton(
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.danger, size: 21),
                  tooltip: lang.t('পোস্ট মুছুন', 'Delete post'),
                  onPressed: onDelete,
                ),
            ],
          ),
          if (post.text.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(post.text,
                style: const TextStyle(fontSize: 14.5, height: 1.45)),
          ],
          if (bytes != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(bytes,
                  width: double.infinity, fit: BoxFit.cover),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              _ActionButton(
                icon: post.likedByMe ? Icons.favorite : Icons.favorite_border,
                color: post.likedByMe ? AppColors.pink : AppColors.textMuted,
                label: '${lang.t('লাইক', 'Like')}'
                    '${post.likeCount > 0 ? ' (${post.likeCount})' : ''}',
                onTap: onLike,
              ),
              const SizedBox(width: 18),
              _ActionButton(
                icon: Icons.mode_comment_outlined,
                color: AppColors.textMuted,
                label: '${lang.t('কমেন্ট', 'Comment')}'
                    '${post.commentCount > 0 ? ' (${post.commentCount})' : ''}',
                onTap: onComment,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Comments of one feed post: list + add comment + delete own comment.
/// Pops with the fresh comment count so the feed card can update.
class FeedCommentsScreen extends StatefulWidget {
  final FeedPost post;

  const FeedCommentsScreen({super.key, required this.post});

  @override
  State<FeedCommentsScreen> createState() => _FeedCommentsScreenState();
}

class _FeedCommentsScreenState extends State<FeedCommentsScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<FeedComment> _comments = const [];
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
      final list =
          await context.read<ApiService>().feedComments(widget.post.id);
      if (mounted) {
        setState(() {
          _comments = list;
          _loading = false;
          _error = null;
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
      final comment =
          await context.read<ApiService>().addFeedComment(widget.post.id, text);
      if (!mounted) return;
      setState(() {
        _comments = [..._comments, comment];
        _input.clear();
        _sending = false;
      });
      _scrollToBottom();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  Future<void> _deleteComment(FeedComment comment) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('কমেন্ট মুছবেন?', 'Delete this comment?')),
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
      await context.read<ApiService>().deleteFeedComment(comment.id);
      if (mounted) {
        setState(() {
          _comments = _comments.where((c) => c.id != comment.id).toList();
        });
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    return GradientScaffold(
      appBar: AppBar(
        title: Text(lang.t('কমেন্ট', 'Comments')),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(_comments.length),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off,
                          message: _error!,
                          onRetry: _load)
                      : _comments.isEmpty
                          ? EmptyState(
                              icon: Icons.mode_comment_outlined,
                              message: lang.t(
                                  'এখনো কোনো কমেন্ট নেই। প্রথম কমেন্টটি করুন!',
                                  'No comments yet. Be the first to comment!'),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                controller: _scroll,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: _comments.length,
                                itemBuilder: (context, i) {
                                  final c = _comments[i];
                                  final mine =
                                      myId != null && c.author.id == myId;
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        UserAvatar(
                                            name: c.author.name,
                                            avatarData: c.author.avatarData,
                                            radius: 17),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: GlassCard(
                                            padding: const EdgeInsets.all(12),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        c.author.name.isNotEmpty
                                                            ? c.author.name
                                                            : lang.t('ইউজার',
                                                                'User'),
                                                        style: const TextStyle(
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 13.5),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    Text(
                                                      relativeTimeLabel(
                                                          lang, c.createdAt),
                                                      style: const TextStyle(
                                                          color: AppColors
                                                              .textMuted,
                                                          fontSize: 11.5),
                                                    ),
                                                    if (mine)
                                                      InkWell(
                                                        onTap: () =>
                                                            _deleteComment(c),
                                                        child: const Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                                  left: 8),
                                                          child: Icon(
                                                              Icons
                                                                  .delete_outline,
                                                              size: 18,
                                                              color: AppColors
                                                                  .danger),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(c.text,
                                                    style: const TextStyle(
                                                        height: 1.4)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLines: 3,
                      minLines: 1,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        hintText: lang.t('কমেন্ট লিখুন…', 'Write a comment…'),
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: _sending ? null : _send,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        gradient: AppColors.primaryGradient,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: _sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.2, color: Colors.white))
                          : const Icon(Icons.send, color: Colors.white),
                    ),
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
