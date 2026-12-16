import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/task_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'admin_task_create_screen.dart';

/// Admin task control: list all tasks, add, edit (title/link/reward/
/// category/instructions), publish/unpublish, delete.
class AdminTasksScreen extends StatefulWidget {
  const AdminTasksScreen({super.key});
  @override
  State<AdminTasksScreen> createState() => _AdminTasksScreenState();
}

class _AdminTasksScreenState extends State<AdminTasksScreen> {
  List<AppTask> _tasks = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final tasks = await context.read<ApiService>().adminTasks();
      if (mounted) setState(() { _tasks = tasks; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = '$e'; });
    }
  }

  Future<void> _toggle(AppTask task) async {
    try {
      await context.read<ApiService>()
          .adminSetTaskPublished(task.id, !task.isPublished);
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
  }

  Future<void> _delete(AppTask task) async {
    final lang = context.read<LanguageController>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(lang.t('টাস্ক ডিলিট করবেন?', 'Delete task?')),
        content: Text(lang.t(
            '"${task.title}" স্থায়ীভাবে মুছে যাবে।',
            '"${task.title}" will be permanently deleted.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text(lang.t('না', 'No'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text(lang.t('ডিলিট', 'Delete'),
                  style: const TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<ApiService>().adminDeleteTask(task.id);
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('টাস্ক নিয়ন্ত্রণ', 'Task Control'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => const AdminTaskCreateScreen()));
          if (mounted) _load();
        },
        icon: const Icon(Icons.add),
        label: Text(lang.t('নতুন টাস্ক', 'New Task')),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(icon: Icons.cloud_off, message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                      children: [
                        for (final task in _tasks) ...[
                          GlassCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Expanded(child: Text(task.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800, fontSize: 15))),
                                  StatusPill(
                                    label: task.isPublished
                                        ? lang.t('চালু', 'Active')
                                        : lang.t('বন্ধ', 'Off'),
                                    color: task.isPublished
                                        ? AppColors.green : AppColors.danger),
                                ]),
                                const SizedBox(height: 6),
                                Text('${task.category.labelBn} • ${formatTaka(task.reward)}',
                                    style: const TextStyle(color: AppColors.textMuted)),
                                if (task.workUrl.isNotEmpty)
                                  Text(task.workUrl,
                                      maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: AppColors.textMuted, fontSize: 12)),
                                const SizedBox(height: 10),
                                Row(children: [
                                  Expanded(child: OutlinedButton.icon(
                                    onPressed: () async {
                                      await Navigator.of(context).push(
                                          MaterialPageRoute(builder: (_) =>
                                              AdminTaskCreateScreen(existing: task)));
                                      if (mounted) _load();
                                    },
                                    icon: const Icon(Icons.edit, size: 16),
                                    label: Text(lang.t('এডিট', 'Edit')))),
                                  const SizedBox(width: 8),
                                  Expanded(child: OutlinedButton.icon(
                                    onPressed: () => _toggle(task),
                                    icon: Icon(task.isPublished
                                        ? Icons.pause_circle : Icons.play_circle, size: 16),
                                    label: Text(task.isPublished
                                        ? lang.t('বন্ধ করুন', 'Turn Off')
                                        : lang.t('চালু করুন', 'Turn On')))),
                                  IconButton(
                                    onPressed: () => _delete(task),
                                    icon: const Icon(Icons.delete_outline,
                                        color: AppColors.danger)),
                                ]),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_tasks.isEmpty)
                          EmptyState(icon: Icons.task_outlined,
                              message: lang.t('কোনো টাস্ক নেই', 'No tasks yet')),
                      ],
                    ),
                  ),
      ),
    );
  }
}
