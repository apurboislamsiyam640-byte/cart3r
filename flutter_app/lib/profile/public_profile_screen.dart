import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../dm/dm_actions.dart';
import '../l10n/app_strings.dart';
import '../models/feed_post.dart';
import '../screens/edit_profile_screen.dart';
import '../screens/feed_screen.dart' show FeedCommentsScreen;
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/feed_post_card.dart';
import '../widgets/user_avatar.dart';
import 'profile_api.dart';
import 'profile_cover.dart';

/// Open a user's full public profile page. [initialName] /
/// [initialUserNo] / [initialAvatarData] (when the caller already knows
/// them, e.g. a feed author row) paint the header instantly while
/// GET /users/:id/profile loads. Returns after the page is popped.
Future<void> openPublicProfile(
  BuildContext context, {
  required String userId,
  String? initialName,
  int? initialUserNo,
  String? initialAvatarData,
}) {
  if (userId.isEmpty) return Future<void>.value();
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PublicProfileScreen(
        userId: userId,
        initialName: initialName,
        initialUserNo: initialUserNo,
        initialAvatarData: initialAvatarData,
      ),
    ),
  );
}

/// Facebook-like public profile page (v1.3.0): cover photo header
/// (gradient fallback), overlapping avatar, name, User ID, bio line,
/// About section (hidden when empty), Message / Audio call / Video call
/// actions for other users (Edit Profile on your own page), and the
/// user's feed posts with the same Like / Comment / Delete behaviour
/// as the Community Feed. Pull to refresh.
///
/// Only public identity is shown — never a WhatsApp number or a Gmail
/// address (the profile model does not even parse them).
class PublicProfileScreen extends StatefulWidget {
  final String userId;
  final String? initialName;
  final int? initialUserNo;
  final String? initialAvatarData;

  const PublicProfileScreen({
    super.key,
    required this.userId,
    this.initialName,
    this.initialUserNo,
    this.initialAvatarData,
  });

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  PublicProfile? _profile;
  List<FeedPost> _posts = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Header data before the fetch lands (or if it fails): whatever the
  /// caller already knew about this user.
  PublicProfile get _placeholder => PublicProfile(
        id: widget.userId,
        name: widget.initialName ?? '',
        userNo: widget.initialUserNo,
        avatarData: widget.initialAvatarData,
      );

  Future<void> _load({bool refresh = false}) async {
    if (!refresh) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final page =
          await ProfileApi(context.read<ApiService>()).profile(widget.userId);
      if (!mounted) return;
      setState(() {
        _profile = page.profile;
        _posts = page.posts;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (_profile != null) {
        // Pull-refresh failed but we still have data: keep showing it.
        showMessage(context, e.message, error: true);
      } else {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      final lang = context.read<LanguageController>();
      final message = lang.t('কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
          'Something went wrong. Please try again.');
      if (_profile != null) {
        showMessage(context, message, error: true);
      } else {
        setState(() {
          _error = message;
          _loading = false;
        });
      }
    }
  }

  Future<void> _toggleLike(FeedPost post) async {
    // Optimistic flip, then reconcile with the server's answer — the
    // same behaviour as the Community Feed card.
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
          final profile = _profile;
          if (profile != null && profile.postCount != null) {
            _profile = PublicProfile(
              id: profile.id,
              name: profile.name,
              userNo: profile.userNo,
              avatarData: profile.avatarData,
              coverData: profile.coverData,
              bio: profile.bio,
              about: profile.about,
              isSelf: profile.isSelf,
              joinedAt: profile.joinedAt,
              postCount: profile.postCount! > 0 ? profile.postCount! - 1 : 0,
            );
          }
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

  Future<void> _editProfile() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    if (mounted) _load(refresh: true);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    final profile = _profile ?? _placeholder;
    final isSelf = profile.isSelf ||
        (myId != null && myId.isNotEmpty && profile.id == myId);
    final name =
        profile.name.isNotEmpty ? profile.name : lang.t('ইউজার', 'User');
    final postCount = profile.postCount ?? _posts.length;

    return GradientScaffold(
      appBar: AppBar(
        title: Text(
          _profile == null ? lang.t('প্রোফাইল', 'Profile') : name,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _load(refresh: true),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              FadeSlideIn(
                child: _header(
                  lang: lang,
                  profile: profile,
                  name: name,
                  isSelf: isSelf,
                  postCount: postCount,
                  showActions: _profile != null,
                ),
              ),
              if (_loading && _profile == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null && _profile == null)
                EmptyState(
                    icon: Icons.cloud_off, message: _error!, onRetry: _load)
              else ...[
                if (profile.hasAbout) ...[
                  const SizedBox(height: 18),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FadeSlideIn(
                      delay: const Duration(milliseconds: 60),
                      child: GlassCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                IconTile(
                                    icon: Icons.info_outline,
                                    color: AppColors.purpleBright,
                                    size: 34,
                                    iconSize: 18),
                                const SizedBox(width: 10),
                                Text(lang.t('সম্পর্কে', 'About'),
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(profile.about.trim(),
                                style: const TextStyle(
                                    fontSize: 14.5, height: 1.5)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SectionHeader(
                    title: lang.t('পোস্ট ($postCount)', 'Posts ($postCount)'),
                  ),
                ),
                const SizedBox(height: 12),
                if (_posts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GlassCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 28),
                      child: Column(
                        children: [
                          const Icon(Icons.dynamic_feed_outlined,
                              size: 42, color: AppColors.textMuted),
                          const SizedBox(height: 10),
                          Text(
                            isSelf
                                ? lang.t(
                                    'আপনি এখনো কোনো পোস্ট করেননি। কমিউনিটি ফিডে প্রথম পোস্টটি করুন!',
                                    'You have not posted yet. Make your first post in the Community Feed!')
                                : lang.t(
                                    'এখনো কোনো পোস্ট নেই।', 'No posts yet.'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final (index, post) in _posts.indexed) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: FadeSlideIn(
                        key: ValueKey('profile-post-${post.id}'),
                        delay: Duration(milliseconds: 40 * (index % 10)),
                        child: FeedPostCard(
                          post: post,
                          isMine: myId != null && post.author.id == myId,
                          onLike: () => _toggleLike(post),
                          onComment: () => _openComments(post),
                          onDelete: () => _deletePost(post),
                          // Already on this user's page: author tap is a
                          // no-op, and the header carries Message/call.
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header({
    required LanguageController lang,
    required PublicProfile profile,
    required String name,
    required bool isSelf,
    required int postCount,
    required bool showActions,
  }) {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            ProfileCover(coverData: profile.coverData),
            Positioned(
              bottom: -52,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppColors.primaryGradient,
                  border: Border.all(color: AppColors.navy, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.purple.withOpacity(0.45),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: UserAvatar(
                    name: profile.name,
                    avatarData: profile.avatarData,
                    radius: 52),
              ),
            ),
          ],
        ),
        const SizedBox(height: 62),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              Text(
                name,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              if (profile.userNo != null) ...[
                const SizedBox(height: 4),
                Text('User ID: #${profile.userNo}',
                    style: TextStyle(
                        color: AppColors.electricBlue,
                        fontWeight: FontWeight.w700)),
              ],
              if (profile.hasBio) ...[
                const SizedBox(height: 8),
                Text(
                  profile.bio.trim(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 14.5, height: 1.45, color: AppColors.textMuted),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (profile.joinedAt != null)
                    _InfoChip(
                      icon: Icons.calendar_month_outlined,
                      label: _joinedLabel(lang, profile.joinedAt!),
                    ),
                  _InfoChip(
                    icon: Icons.dynamic_feed_outlined,
                    label: lang.t('$postCountটি পোস্ট',
                        postCount == 1 ? '1 post' : '$postCount posts'),
                  ),
                ],
              ),
              if (showActions) ...[
                const SizedBox(height: 18),
                if (isSelf)
                  GradientButton(
                    label: lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'),
                    icon: Icons.edit_outlined,
                    onPressed: _editProfile,
                  )
                else ...[
                  GradientButton(
                    label: lang.t('মেসেজ করুন', 'Message'),
                    icon: Icons.chat_bubble_outline,
                    onPressed: () => openDmChat(context, profile.dmUser),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _CallButton(
                          icon: Icons.call_outlined,
                          label: lang.t('অডিও কল', 'Audio call'),
                          onPressed: () => startUserCall(context,
                              userId: profile.id, peerName: name, video: false),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _CallButton(
                          icon: Icons.videocam_outlined,
                          label: lang.t('ভিডিও কল', 'Video call'),
                          onPressed: () => startUserCall(context,
                              userId: profile.id, peerName: name, video: true),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CallButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const _CallButton(
      {required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 19),
        label: Text(label, overflow: TextOverflow.ellipsis),
        style: OutlinedButton.styleFrom(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.electricBlue),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

/// "যোগ দিয়েছেন জানুয়ারি ২০২৬" / "Joined January 2026" — month + year
/// only, like Facebook, with Bengali digits in Bengali mode.
String _joinedLabel(LanguageController lang, DateTime joinedAt) {
  const bnMonths = [
    'জানুয়ারি',
    'ফেব্রুয়ারি',
    'মার্চ',
    'এপ্রিল',
    'মে',
    'জুন',
    'জুলাই',
    'আগস্ট',
    'সেপ্টেম্বর',
    'অক্টোবর',
    'নভেম্বর',
    'ডিসেম্বর',
  ];
  const enMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final local = joinedAt.toLocal();
  if (lang.isEnglish) {
    return 'Joined ${enMonths[local.month - 1]} ${local.year}';
  }
  return 'যোগ দিয়েছেন ${bnMonths[local.month - 1]} ${_bnDigits(local.year)}';
}

String _bnDigits(int n) {
  const digits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  return n.toString().split('').map((c) {
    final i = int.tryParse(c);
    return i == null ? c : digits[i];
  }).join();
}
