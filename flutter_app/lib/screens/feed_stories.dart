import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/feed_post.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/image_picker_helper.dart';
import '../widgets/relative_time.dart';
import '../widgets/user_avatar.dart';

/// Facebook-style 24-hour stories at the top of the Feed: a row of
/// avatar circles (own first, with a "+" to add), an add-story screen
/// (photo and/or short text), and a full-screen viewer with progress
/// bars and ~5s auto-advance. Expired stories never reach the app —
/// the server only serves live ones.

class StoryCirclesRow extends StatelessWidget {
  final List<StoryGroup> groups;

  /// Called after a story is added/deleted so the Feed can reload.
  final VoidCallback onChanged;

  const StoryCirclesRow(
      {super.key, required this.groups, required this.onChanged});

  Future<void> _addStory(BuildContext context) async {
    final added = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const AddStoryScreen()));
    if (added == true) onChanged();
  }

  Future<void> _openViewer(BuildContext context, int groupIndex) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => StoryViewerScreen(
        groups: groups,
        initialGroup: groupIndex,
        onChanged: onChanged,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final me = context.watch<AuthProvider>().user;
    final myGroupIndex =
        groups.indexWhere((g) => me != null && g.user.id == me.id);
    final others = [
      for (final (i, g) in groups.indexed)
        if (i != myGroupIndex) (i, g),
    ];
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // Own circle first, always, with the "+" add badge.
          _StoryCircle(
            name: lang.t('আপনার স্টোরি', 'Your story'),
            avatarData: me?.avatarData,
            hasStory: myGroupIndex >= 0,
            showAddBadge: true,
            onTap: () => myGroupIndex >= 0
                ? _openViewer(context, myGroupIndex)
                : _addStory(context),
            onAddTap: () => _addStory(context),
          ),
          for (final (index, group) in others)
            _StoryCircle(
              name: group.user.name.isNotEmpty
                  ? group.user.name
                  : lang.t('ইউজার', 'User'),
              avatarData: group.user.avatarData,
              hasStory: true,
              showAddBadge: false,
              onTap: () => _openViewer(context, index),
            ),
        ],
      ),
    );
  }
}

class _StoryCircle extends StatelessWidget {
  final String name;
  final String? avatarData;
  final bool hasStory;
  final bool showAddBadge;
  final VoidCallback onTap;
  final VoidCallback? onAddTap;

  const _StoryCircle({
    required this.name,
    required this.avatarData,
    required this.hasStory,
    required this.showAddBadge,
    required this.onTap,
    this.onAddTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasStory ? AppColors.primaryGradient : null,
                    border: hasStory
                        ? null
                        : Border.all(
                            color: Colors.white.withOpacity(0.25), width: 1.5),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.navy,
                    ),
                    child: UserAvatar(
                        name: name, avatarData: avatarData, radius: 27),
                  ),
                ),
                if (showAddBadge)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: GestureDetector(
                      onTap: onAddTap,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.navy, width: 2),
                        ),
                        child: const Icon(Icons.add,
                            size: 15, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 68,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Add a story: optional photo (downscaled ≤750KB JPEG) + optional text
/// (≤500 chars); at least one is required, the server enforces the rest.
class AddStoryScreen extends StatefulWidget {
  const AddStoryScreen({super.key});

  @override
  State<AddStoryScreen> createState() => _AddStoryScreenState();
}

class _AddStoryScreenState extends State<AddStoryScreen> {
  final _text = TextEditingController();
  String? _imageData;
  bool _picking = false;
  bool _posting = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) setState(() => _imageData = data);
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

  Future<void> _post() async {
    final lang = context.read<LanguageController>();
    final text = _text.text.trim();
    if (text.isEmpty && _imageData == null) {
      showMessage(
          context,
          lang.t('স্টোরিতে একটি ছবি অথবা কিছু লেখা যোগ করুন।',
              'Add a photo or some text to your story.'),
          error: true);
      return;
    }
    setState(() => _posting = true);
    try {
      await context
          .read<ApiService>()
          .createFeedStory(text: text, imageData: _imageData);
      if (!mounted) return;
      showMessage(
          context,
          lang.t('স্টোরি যোগ হয়েছে! ২৪ ঘণ্টা থাকবে।',
              'Story added! It stays for 24 hours.'));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final previewBytes = _imageData == null
        ? null
        : () {
            try {
              return base64Decode(_imageData!);
            } catch (_) {
              return null;
            }
          }();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('স্টোরি যোগ করুন', 'Add Story'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: _picking ? null : _pickImage,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 4 / 5,
                    child: previewBytes != null
                        ? Image.memory(previewBytes, fit: BoxFit.cover)
                        : Container(
                            color: Colors.white.withOpacity(0.06),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _picking
                                    ? const CircularProgressIndicator()
                                    : Icon(Icons.add_photo_alternate_outlined,
                                        size: 46,
                                        color: AppColors.electricBlue),
                                const SizedBox(height: 10),
                                Text(lang.t('ছবি বেছে নিন', 'Pick a photo'),
                                    style: const TextStyle(
                                        color: AppColors.textMuted)),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
              if (previewBytes != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _imageData = null),
                    icon: const Icon(Icons.close, size: 17),
                    label: Text(lang.t('ছবি সরান', 'Remove photo')),
                  ),
                ),
              const SizedBox(height: 14),
              TextField(
                controller: _text,
                maxLength: 500,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: lang.t('লেখা (ঐচ্ছিক)', 'Text (optional)'),
                  hintText: lang.t('কিছু লিখুন…', 'Write something…'),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                lang.t('স্টোরি ২৪ ঘণ্টা পর নিজে থেকেই মুছে যাবে।',
                    'Your story disappears automatically after 24 hours.'),
                style:
                    const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
              ),
              const SizedBox(height: 18),
              GradientButton(
                label: lang.t('স্টোরি দিন', 'Post Story'),
                icon: Icons.auto_awesome_outlined,
                loading: _posting,
                onPressed: _posting ? null : _post,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen story viewer: progress segments, author header, tap
/// right/left to move, ~5s auto-advance per story, close button, and a
/// delete button on your own stories.
class StoryViewerScreen extends StatefulWidget {
  final List<StoryGroup> groups;
  final int initialGroup;
  final VoidCallback onChanged;

  const StoryViewerScreen({
    super.key,
    required this.groups,
    required this.initialGroup,
    required this.onChanged,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late List<StoryGroup> _groups;
  late int _groupIndex;
  int _storyIndex = 0;
  late final AnimationController _progress;

  StoryGroup get _group => _groups[_groupIndex];
  FeedStory get _story => _group.stories[_storyIndex];

  @override
  void initState() {
    super.initState();
    _groups = List.of(widget.groups);
    _groupIndex = widget.initialGroup.clamp(0, _groups.length - 1);
    _progress =
        AnimationController(vsync: this, duration: const Duration(seconds: 5))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) _next();
          });
    _progress.forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _restart() {
    _progress
      ..reset()
      ..forward();
  }

  void _next() {
    if (_storyIndex < _group.stories.length - 1) {
      setState(() => _storyIndex++);
      _restart();
    } else if (_groupIndex < _groups.length - 1) {
      setState(() {
        _groupIndex++;
        _storyIndex = 0;
      });
      _restart();
    } else {
      Navigator.of(context).pop();
    }
  }

  void _previous() {
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _restart();
    } else if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _storyIndex = _groups[_groupIndex].stories.length - 1;
      });
      _restart();
    } else {
      _restart();
    }
  }

  Future<void> _deleteOwn() async {
    final lang = context.read<LanguageController>();
    final api = context.read<ApiService>();
    _progress.stop();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('স্টোরি মুছবেন?', 'Delete this story?')),
        content: Text(lang.t('স্টোরিটি এখনই সবার কাছ থেকে মুছে যাবে।',
            'The story will be removed for everyone right away.')),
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
    if (confirmed != true) {
      if (mounted) _progress.forward();
      return;
    }
    try {
      await api.deleteFeedStory(_story.id);
      widget.onChanged();
      if (!mounted) return;
      showMessage(
          context, lang.t('স্টোরি মুছে ফেলা হয়েছে।', 'Story deleted.'));
      final remaining = [
        for (final s in _group.stories)
          if (s.id != _story.id) s,
      ];
      if (remaining.isEmpty) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _groups[_groupIndex] =
            StoryGroup(user: _group.user, stories: remaining);
        if (_storyIndex >= remaining.length) {
          _storyIndex = remaining.length - 1;
        }
      });
      _restart();
    } on ApiException catch (e) {
      if (mounted) {
        showMessage(context, e.message, error: true);
        _progress.forward();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final myId = context.watch<AuthProvider>().user?.id;
    final isMine = myId != null && _group.user.id == myId;
    final bytes = _story.imageBytes;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Story content: photo full-bleed, or gradient + big text.
            if (bytes != null)
              Image.memory(bytes, fit: BoxFit.contain)
            else
              Container(
                decoration: BoxDecoration(gradient: AppColors.balanceGradient),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(32),
                child: Text(
                  _story.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.w800, height: 1.4),
                ),
              ),
            // Caption over the photo.
            if (bytes != null && _story.text.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 28,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(_story.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15.5, height: 1.4)),
                ),
              ),
            // Tap zones: left = previous, right = next.
            Row(
              children: [
                Expanded(
                    child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: _previous)),
                Expanded(
                    flex: 2,
                    child: GestureDetector(
                        behavior: HitTestBehavior.translucent, onTap: _next)),
              ],
            ),
            // Progress segments + author header.
            Positioned(
              top: 10,
              left: 12,
              right: 12,
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final (i, _) in _group.stories.indexed) ...[
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: i < _storyIndex
                                ? Container(height: 3, color: Colors.white)
                                : i > _storyIndex
                                    ? Container(
                                        height: 3,
                                        color: Colors.white.withOpacity(0.35))
                                    : AnimatedBuilder(
                                        animation: _progress,
                                        builder: (context, _) =>
                                            LinearProgressIndicator(
                                          value: _progress.value,
                                          minHeight: 3,
                                          backgroundColor:
                                              Colors.white.withOpacity(0.35),
                                          valueColor:
                                              const AlwaysStoppedAnimation(
                                                  Colors.white),
                                        ),
                                      ),
                          ),
                        ),
                        if (i < _group.stories.length - 1)
                          const SizedBox(width: 5),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      UserAvatar(
                          name: _group.user.name,
                          avatarData: _group.user.avatarData,
                          radius: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _group.user.name.isNotEmpty
                                  ? _group.user.name
                                  : lang.t('ইউজার', 'User'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(relativeTimeLabel(lang, _story.createdAt),
                                style: TextStyle(
                                    color: Colors.white.withOpacity(0.75),
                                    fontSize: 12)),
                          ],
                        ),
                      ),
                      if (isMine)
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: Colors.white),
                          tooltip: lang.t('স্টোরি মুছুন', 'Delete story'),
                          onPressed: _deleteOwn,
                        ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        tooltip: lang.t('বন্ধ করুন', 'Close'),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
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
