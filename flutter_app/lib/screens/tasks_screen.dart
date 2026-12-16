import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/task_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
import '../widgets/shimmer_cards.dart';
import '../widgets/coming_soon_card.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'task_details_screen.dart';

/// Available Tasks, laid out after the approved design sample: header,
/// filter chips (All / Active / Completed), search bar, a featured neon
/// task card with a big Start button, then the remaining task rows and
/// the Coming Soon categories. Only Data Entry tasks are live.
class TasksScreen extends StatefulWidget {
  /// True when pushed as its own page (from Home) instead of a tab.
  final bool standalone;
  const TasksScreen({super.key, this.standalone = false});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<AppTask> _tasks = const [];
  bool _loading = true;
  String? _error;
  String _filter = 'all'; // all | active | completed
  String _query = '';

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
      final tasks = await context.read<ApiService>().tasks();
      if (mounted) {
        setState(() {
          _tasks = tasks;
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
      // Non-API failure (e.g. a malformed payload failing to parse):
      // the spinner must still exit, landing on the retryable error view.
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

  bool _matches(AppTask t) {
    final done = t.myStatus == 'submitted' ||
        t.myStatus == 'approved' ||
        t.myStatus == 'completed';
    if (_filter == 'active' && done) return false;
    if (_filter == 'completed' && !done) return false;
    if (_query.isNotEmpty &&
        !t.title.toLowerCase().contains(_query.toLowerCase())) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    // Every published task is live now, whatever its category. A
    // category shows a "Coming Soon" row only while the admin has not
    // published any task under it.
    // Active/published tasks always on top, then the rest.
    final live = AppTask.sortedActiveFirst(_tasks.where(_matches).toList());
    final presentCategories = _tasks.map((t) => t.category).toSet();
    final featured = live.isNotEmpty ? live.first : null;
    final rest = live.length > 1 ? live.sublist(1) : <AppTask>[];

    final content = SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Row(
              children: [
                if (widget.standalone)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lang.t('উপলব্ধ টাস্ক', 'Available Tasks'),
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800)),
                      Text(
                        lang.t('টাস্ক সম্পন্ন করুন ও টাকা আয় করুন',
                            'Complete tasks & earn money'),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.07),
                    border: Border.all(color: Colors.white.withOpacity(0.16)),
                  ),
                  child: IconButton(
                      onPressed: _load, icon: const Icon(Icons.refresh)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // ---- Filter chips: selected = gradient filled ----
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                _chip(lang.t('সব', 'All'), _filter == 'all',
                    () => setState(() => _filter = 'all')),
                _chip(lang.t('সক্রিয়', 'Active'), _filter == 'active',
                    () => setState(() => _filter = 'active')),
                _chip(lang.t('সম্পন্ন', 'Completed'), _filter == 'completed',
                    () => setState(() => _filter = 'completed')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // ---- Search bar ----
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: lang.t('টাস্ক খুঁজুন...', 'Search tasks...'),
                prefixIcon: const Icon(Icons.search),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: _loading
                ? const ShimmerCards()
                : _error != null
                    ? EmptyState(
                        icon: Icons.cloud_off, message: _error!, onRetry: _load)
                    : RefreshIndicator(
                        onRefresh: () async { AdRefresh.bump(); await _load(); },
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                          children: [
                            if (live.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 24),
                                child: EmptyState(
                                  icon: Icons.assignment_outlined,
                                  message: lang.t(
                                      'এখন কোনো টাস্ক নেই। নতুন টাস্ক এলে নোটিফিকেশনে জানিয়ে দেওয়া হবে।',
                                      'No task is available right now. You will be notified when a new task arrives.'),
                                ),
                              ),
                            if (featured != null)
                              FadeSlideIn(
                                key: ValueKey('task-featured-${featured.id}'),
                                child: _FeaturedTaskCard(task: featured),
                              ),
                            // Visible banner ad slot (Admin Panel → Ads):
                            // below the featured card, above the task list.
                            // Renders nothing when ads are off/unset.
                            const AdSlotBanner(slot: 'tasks', topSpacing: 12),
                            for (final (i, task) in rest.indexed)
                              FadeSlideIn(
                                key: ValueKey('task-row-${task.id}'),
                                delay: Duration(
                                    milliseconds: 60 * (i + 1).clamp(0, 6)),
                                child: _TaskTile(task: task),
                              ),
                            const SizedBox(height: 12),
                            Text(
                                lang.t(
                                    'অন্যান্য টাস্কের ধরন', 'More Task Types'),
                                style: const TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            if (!presentCategories
                                .contains(TaskCategory.survey))
                              const ComingSoonRow(
                                category: TaskCategory.survey,
                                icon: Icons.fact_check,
                                color: AppColors.green,
                              ),
                            if (!presentCategories.contains(TaskCategory.video))
                              const ComingSoonRow(
                                category: TaskCategory.video,
                                icon: Icons.play_circle_fill,
                                color: AppColors.pink,
                              ),
                            if (!presentCategories
                                .contains(TaskCategory.appInstall))
                              const ComingSoonRow(
                                category: TaskCategory.appInstall,
                                icon: Icons.download,
                                color: AppColors.orange,
                              ),
                            if (!presentCategories
                                .contains(TaskCategory.imageTagging))
                              const ComingSoonRow(
                                category: TaskCategory.imageTagging,
                                icon: Icons.image,
                                color: AppColors.cyan,
                              ),
                            if (!presentCategories
                                .contains(TaskCategory.facebook))
                              const SocialComingSoonRow(
                                  category: TaskCategory.facebook),
                            if (!presentCategories
                                .contains(TaskCategory.youtube))
                              const SocialComingSoonRow(
                                  category: TaskCategory.youtube),
                            if (!presentCategories
                                .contains(TaskCategory.instagram))
                              const SocialComingSoonRow(
                                  category: TaskCategory.instagram),
                            if (!presentCategories
                                .contains(TaskCategory.whatsapp))
                              const SocialComingSoonRow(
                                  category: TaskCategory.whatsapp),
                            if (!presentCategories.contains(TaskCategory.gmail))
                              const SocialComingSoonRow(
                                  category: TaskCategory.gmail),
                            const SizedBox(height: 6),
                            GlassCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  Icon(Icons.shield_outlined,
                                      color: AppColors.electricBlue, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      lang.t(
                                          'নতুন টাস্ক যোগ হলেই নোটিফিকেশনে জানিয়ে দেওয়া হবে।',
                                          'You will get a notification whenever a new task is added.'),
                                      style: const TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 12.5),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );

    if (!widget.standalone) return content;
    return GradientScaffold(body: content);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            gradient: selected ? AppColors.primaryGradient : null,
            color: selected ? null : Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: selected
                    ? Colors.transparent
                    : Colors.white.withOpacity(0.18)),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : AppColors.textMuted)),
        ),
      ),
    );
  }
}

/// Big neon featured card for the first available task (sample style).
class _FeaturedTaskCard extends StatelessWidget {
  final AppTask task;
  const _FeaturedTaskCard({required this.task});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.purple.withOpacity(0.40),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: GlassCard(
          gradient: AppColors.balanceGradient,
          radius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IconTile(
                    icon: Icons.description,
                    color: AppColors.electricBlue,
                    size: 52,
                    iconSize: 26,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(task.title,
                            style: const TextStyle(
                                fontSize: 16.5, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                  color: AppColors.green,
                                  shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 5),
                            Text(
                                task.isPublished
                                    ? lang.t('সক্রিয়', 'Active')
                                    : lang.t('বন্ধ আছে', 'Paused'),
                                style: const TextStyle(
                                    color: AppColors.green,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                        if (task.estimatedMinutes > 0) ...[
                          const SizedBox(height: 3),
                          Text(
                            lang.t(
                                'সহজ • প্রায় ${task.estimatedMinutes} মিনিট',
                                'Easy • about ${task.estimatedMinutes} min'),
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (task.myStatus != null)
                    StatusPill(
                      label: _statusBn(task.myStatus!),
                      color: task.myStatus == 'approved' ||
                              task.myStatus == 'completed'
                          ? AppColors.green
                          : AppColors.orange,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.28),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.14)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lang.t('পুরস্কার', 'Reward'),
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                          Text(formatTaka(task.reward),
                              style: const TextStyle(
                                  fontSize: 19, fontWeight: FontWeight.w900)),
                        ],
                      ),
                    ),
                    Container(
                        width: 1,
                        height: 34,
                        color: Colors.white.withOpacity(0.18)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(lang.t('সময় লাগবে', 'Time Needed'),
                              style: const TextStyle(
                                  color: Colors.white60, fontSize: 12)),
                          Text(
                            task.estimatedMinutes > 0
                                ? lang.t('${task.estimatedMinutes} মিনিট',
                                    '${task.estimatedMinutes} min')
                                : '—',
                            style: const TextStyle(
                                fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              GradientButton(
                label: lang.t('শুরু করুন', 'Start'),
                icon: Icons.arrow_forward,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => TaskDetailsScreen(task: task))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  final AppTask task;
  const _TaskTile({required this.task});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: task))),
        child: Row(
          children: [
            IconTile(
              icon: Icons.edit_note,
              color: AppColors.electricBlue,
              size: 48,
              iconSize: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.title,
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.w700)),
                  Text(task.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textMuted)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(formatTaka(task.reward),
                          style: const TextStyle(
                              color: AppColors.gold,
                              fontWeight: FontWeight.w800)),
                      if (task.estimatedMinutes > 0) ...[
                        const SizedBox(width: 10),
                        const Icon(Icons.schedule,
                            size: 14, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text('~ ${task.estimatedMinutes} মিনিট',
                            style: const TextStyle(color: AppColors.textMuted)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (task.myStatus != null)
              StatusPill(
                label: _statusBn(task.myStatus!),
                color:
                    task.myStatus == 'approved' || task.myStatus == 'completed'
                        ? AppColors.green
                        : AppColors.orange,
              )
            else
              const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

String _statusBn(String status) => switch (status) {
      'started' => 'চলমান',
      'submitted' => 'জমা হয়েছে',
      'approved' => 'অনুমোদিত',
      'completed' => 'সম্পন্ন',
      'rejected' => 'বাতিল',
      _ => status,
    };
