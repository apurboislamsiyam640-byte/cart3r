import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/feed_post.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/relative_time.dart';
import '../widgets/user_avatar.dart';

/// Admin: community Feed moderation. Every live post, newest first;
/// delete a post, or ban/unban its author from posting (posts +
/// comments) right from the row. The server audit-logs both actions.
class AdminFeedScreen extends StatefulWidget {
  const AdminFeedScreen({super.key});

  @override
  State<AdminFeedScreen> createState() => _AdminFeedScreenState();
}

class _AdminFeedScreenState extends State<AdminFeedScreen> {
  List<FeedPost> _posts = const [];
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
      final list = await context.read<ApiService>().adminFeed();
      if (mounted) {
        setState(() {
          _posts = list;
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

  Future<void> _deletePost(FeedPost post) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('পোস্ট মুছবেন?', 'Delete this post?')),
        content: Text(lang.t(
            '${post.author.name}-এর পোস্টটি ফিড থেকে মুছে যাবে।',
            'The post by ${post.author.name} will be removed from the feed.')),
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
      await context.read<ApiService>().adminDeleteFeedPost(post.id);
      if (mounted) {
        showMessage(
            context, lang.t('পোস্ট মুছে ফেলা হয়েছে।', 'Post deleted.'));
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _togglePosting(FeedPost post) async {
    final lang = context.read<LanguageController>();
    final author = post.author;
    final ban = author.canPost;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(ban
            ? lang.t('পোস্ট বন্ধ করবেন?', 'Ban from posting?')
            : lang.t('পোস্টের অনুমতি ফিরিয়ে দেবেন?', 'Allow posting again?')),
        content: Text(ban
            ? lang.t('${author.name} আর ফিডে পোস্ট বা কমেন্ট করতে পারবে না।',
                '${author.name} will no longer be able to post or comment in the feed.')
            : lang.t('${author.name} আবার ফিডে পোস্ট করতে পারবে।',
                '${author.name} will be able to post in the feed again.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(lang.t('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(ban
                  ? lang.t('বন্ধ করুন', 'Ban')
                  : lang.t('অনুমতি দিন', 'Allow'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<ApiService>()
          .adminSetUserPosting(author.id, canPost: !ban);
      if (mounted) {
        showMessage(
            context,
            ban
                ? lang.t('পোস্ট বন্ধ করা হয়েছে।', 'Posting banned.')
                : lang.t('পোস্টের অনুমতি ফিরিয়ে দেওয়া হয়েছে।',
                    'Posting allowed again.'));
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('ফিড মডারেশন', 'Feed Moderation'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off, message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _posts.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              const SizedBox(height: 120),
                              EmptyState(
                                icon: Icons.dynamic_feed_outlined,
                                message: lang.t('ফিডে এখনো কোনো পোস্ট নেই।',
                                    'No posts in the feed yet.'),
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _posts.length,
                            itemBuilder: (context, i) {
                              final post = _posts[i];
                              final bytes = post.imageBytes;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: GlassCard(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          UserAvatar(
                                              name: post.author.name,
                                              avatarData:
                                                  post.author.avatarData,
                                              radius: 18),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  post.author.name.isNotEmpty
                                                      ? post.author.name
                                                      : lang.t('ইউজার', 'User'),
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                Text(
                                                  [
                                                    if (post.author.userNo !=
                                                        null)
                                                      'User ID: #${post.author.userNo}',
                                                    relativeTimeLabel(
                                                        lang, post.createdAt),
                                                  ].join(' • '),
                                                  style: const TextStyle(
                                                      color:
                                                          AppColors.textMuted,
                                                      fontSize: 12),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (!post.author.canPost)
                                            StatusPill(
                                              label: lang.t('পোস্ট বন্ধ',
                                                  'Posting banned'),
                                              color: AppColors.danger,
                                            ),
                                        ],
                                      ),
                                      if (post.text.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Text(post.text,
                                            style:
                                                const TextStyle(height: 1.45)),
                                      ],
                                      if (bytes != null) ...[
                                        const SizedBox(height: 10),
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: Image.memory(bytes,
                                              width: double.infinity,
                                              height: 180,
                                              fit: BoxFit.cover),
                                        ),
                                      ],
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          const Icon(Icons.favorite_border,
                                              size: 17,
                                              color: AppColors.textMuted),
                                          const SizedBox(width: 4),
                                          Text('${post.likeCount}',
                                              style: const TextStyle(
                                                  color: AppColors.textMuted,
                                                  fontSize: 12.5)),
                                          const SizedBox(width: 14),
                                          const Icon(
                                              Icons.mode_comment_outlined,
                                              size: 17,
                                              color: AppColors.textMuted),
                                          const SizedBox(width: 4),
                                          Text('${post.commentCount}',
                                              style: const TextStyle(
                                                  color: AppColors.textMuted,
                                                  fontSize: 12.5)),
                                          const Spacer(),
                                          TextButton.icon(
                                            onPressed: () =>
                                                _togglePosting(post),
                                            icon: Icon(
                                                post.author.canPost
                                                    ? Icons.block_outlined
                                                    : Icons
                                                        .check_circle_outline,
                                                size: 17),
                                            label: Text(post.author.canPost
                                                ? lang.t('পোস্ট বন্ধ', 'Ban')
                                                : lang.t(
                                                    'অনুমতি দিন', 'Unban')),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline,
                                                color: AppColors.danger),
                                            tooltip: lang.t(
                                                'পোস্ট মুছুন', 'Delete post'),
                                            onPressed: () => _deletePost(post),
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
    );
  }
}
