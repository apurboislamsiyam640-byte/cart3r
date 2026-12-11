import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/feed_post.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';
import 'relative_time.dart';
import 'user_avatar.dart';

/// Shared feed post card, used by the Community Feed and by public
/// profile pages (a user's own posts) so Like / Comment / Delete /
/// Message look and behave identically in both places. Callers own the
/// state and pass callbacks; the card itself is pure presentation.

/// One feed post card: author row, text, optional photo, Like/Comment row.
class FeedPostCard extends StatelessWidget {
  final FeedPost post;
  final bool isMine;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onDelete;

  /// Author avatar/name tap -> full public profile. Null disables
  /// the tap (e.g. already on that user's profile page).
  final VoidCallback? onAuthorTap;

  /// Message action -> direct-message chat with the author. Null
  /// hides the Message action (the profile page has its own).
  final VoidCallback? onMessage;

  const FeedPostCard({
    super.key,
    required this.post,
    required this.isMine,
    required this.onLike,
    required this.onComment,
    required this.onDelete,
    this.onAuthorTap,
    this.onMessage,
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
              Expanded(
                child: InkWell(
                  onTap: onAuthorTap,
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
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
                    ],
                  ),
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
              if (!isMine && onMessage != null) ...[
                const SizedBox(width: 18),
                _ActionButton(
                  icon: Icons.chat_bubble_outline,
                  color: AppColors.textMuted,
                  label: lang.t('মেসেজ', 'Message'),
                  onTap: onMessage!,
                ),
              ],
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
