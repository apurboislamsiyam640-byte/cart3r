import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/task_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/coming_soon_card.dart';
import '../widgets/common_widgets.dart';
import 'task_details_screen.dart';

/// Available Tasks list. Only Data Entry tasks are live; other categories
/// appear as animated Coming Soon cards.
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
  TaskCategory? _filter; // null = all live tasks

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
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = _tasks
        .where((t) => t.category.isLive)
        .where((t) => _filter == null || t.category == _filter)
        .toList();

    final content = SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                const Expanded(
                  child: Text('উপলব্ধ টাস্ক',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                    onPressed: _load, icon: const Icon(Icons.refresh)),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip('সব', _filter == null, () => setState(() => _filter = null)),
                _chip('ডাটা এন্ট্রি', _filter == TaskCategory.dataEntry,
                    () => setState(() => _filter = TaskCategory.dataEntry)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? EmptyState(
                        icon: Icons.cloud_off,
                        message: _error!,
                        onRetry: _load)
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                          children: [
                            if (live.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: EmptyState(
                                  icon: Icons.assignment_outlined,
                                  message:
                                      'এখন কোনো ডাটা এন্ট্রি টাস্ক নেই। নতুন টাস্ক এলে নোটিফিকেশন পাবেন।',
                                ),
                              ),
                            for (final task in live) _TaskTile(task: task),
                            const SizedBox(height: 10),
                            const Text('অন্যান্য টাস্কের ধরন',
                                style: TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 10),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 1.45,
                              children: const [
                                ComingSoonCard(
                                  category: TaskCategory.survey,
                                  icon: Icons.fact_check,
                                  color: AppColors.green,
                                ),
                                ComingSoonCard(
                                  category: TaskCategory.video,
                                  icon: Icons.play_circle_fill,
                                  color: AppColors.pink,
                                ),
                                ComingSoonCard(
                                  category: TaskCategory.appInstall,
                                  icon: Icons.download,
                                  color: AppColors.orange,
                                ),
                                ComingSoonCard(
                                  category: TaskCategory.imageTagging,
                                  icon: Icons.image,
                                  color: AppColors.cyan,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );

    if (!widget.standalone) return content;
    return GradientScaffold(
      appBar: AppBar(title: const Text('উপলব্ধ টাস্ক')),
      body: content,
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: AppColors.purple,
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
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => TaskDetailsScreen(task: task))),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.electricBlue.withOpacity(0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.edit_note,
                  color: AppColors.electricBlue, size: 28),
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
                              color: Color(0xFFFFC93C),
                              fontWeight: FontWeight.w800)),
                      if (task.estimatedMinutes > 0) ...[
                        const SizedBox(width: 10),
                        const Icon(Icons.schedule,
                            size: 14, color: AppColors.textMuted),
                        const SizedBox(width: 3),
                        Text('~ ${task.estimatedMinutes} মিনিট',
                            style:
                                const TextStyle(color: AppColors.textMuted)),
                      ],
                    ],
                  ),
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
