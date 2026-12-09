import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/task_model.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Task details: instructions, reward, Start (opens the admin-provided
/// Google Sheets / Forms link), optional proof attachment via the system
/// file picker, then Submit. Reward is credited only after admin approval
/// (server-side).
class TaskDetailsScreen extends StatefulWidget {
  final AppTask task;
  const TaskDetailsScreen({super.key, required this.task});

  @override
  State<TaskDetailsScreen> createState() => _TaskDetailsScreenState();
}

class _TaskDetailsScreenState extends State<TaskDetailsScreen> {
  late String? _status = widget.task.myStatus;
  String? _proofName;
  bool _busy = false;

  Future<void> _start() async {
    final url = widget.task.workUrl;
    if (url.isEmpty) {
      showMessage(context, 'এই টাস্কের কাজের লিংক এখনো দেওয়া হয়নি।',
          error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<ApiService>().startTask(widget.task.id);
      final uri = Uri.parse(url);
      final opened =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showMessage(context, 'লিংকটি খোলা যাচ্ছে না।', error: true);
        return;
      }
      if (mounted) setState(() => _status = 'started');
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickProof() async {
    // System file picker — no storage permission needed.
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (result != null && result.files.isNotEmpty) {
      setState(() => _proofName = result.files.single.name);
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await context.read<ApiService>().submitTask(
            widget.task.id,
            note: _proofName == null ? null : 'প্রমাণ: $_proofName',
          );
      if (mounted) {
        setState(() => _status = 'submitted');
        showMessage(context,
            'টাস্ক জমা হয়েছে! Admin যাচাই করে অনুমোদন দিলে reward ওয়ালেটে যোগ হবে।');
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final started = _status == 'started' || _status == 'submitted';
    final submitted = _status == 'submitted' ||
        _status == 'approved' ||
        _status == 'completed';

    return GradientScaffold(
      appBar: AppBar(title: const Text('টাস্কের বিবরণ')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GlassCard(
              gradient: AppColors.balanceGradient,
              child: Row(
                children: [
                  const Icon(Icons.laptop_mac, size: 54, color: Colors.white),
                  const Spacer(),
                  StatusPill(
                    label: task.category.labelBn,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(task.title,
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(task.description,
                style: const TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: GlassCard(
                    child: Column(
                      children: [
                        const Icon(Icons.monetization_on,
                            color: Color(0xFFFFC93C)),
                        const SizedBox(height: 6),
                        Text(formatTaka(task.reward),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                        const Text('Reward',
                            style: TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassCard(
                    child: Column(
                      children: [
                        const Icon(Icons.schedule,
                            color: AppColors.electricBlue),
                        const SizedBox(height: 6),
                        Text('${task.estimatedMinutes} মিনিট',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                        const Text('আনুমানিক সময়',
                            style: TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (task.deadline != null) ...[
              const SizedBox(height: 12),
              Text(
                'শেষ সময়: ${task.deadline!.day}/${task.deadline!.month}/${task.deadline!.year}',
                style: const TextStyle(color: AppColors.orange),
              ),
            ],
            const SizedBox(height: 18),
            const Text('নির্দেশনা:',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (task.instructions.isNotEmpty)
              Text(task.instructions)
            else ...[
              const _InstructionLine('সঠিক তথ্য এন্ট্রি করুন'),
              const _InstructionLine('ভুয়া তথ্য দেওয়া যাবে না'),
              const _InstructionLine('কাজ শেষে Submit করুন'),
            ],
            if (task.submissionInstructions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(task.submissionInstructions,
                  style: const TextStyle(color: AppColors.textMuted)),
            ],
            const SizedBox(height: 20),
            if (!started)
              GradientButton(
                label: 'টাস্ক শুরু করুন',
                icon: Icons.arrow_forward,
                loading: _busy,
                onPressed: _busy ? null : _start,
              )
            else if (!submitted) ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickProof,
                icon: const Icon(Icons.attach_file),
                label: Text(_proofName ?? 'প্রমাণ যোগ করুন (ঐচ্ছিক)'),
              ),
              const SizedBox(height: 12),
              GradientButton(
                label: 'টাস্ক জমা দিন (Submit)',
                loading: _busy,
                onPressed: _busy ? null : _submit,
              ),
            ] else
              GlassCard(
                child: Row(
                  children: [
                    const Icon(Icons.verified, color: AppColors.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _status == 'approved' || _status == 'completed'
                            ? 'টাস্ক অনুমোদিত! Reward ওয়ালেটে যোগ হয়েছে।'
                            : 'জমা হয়েছে — Admin-এর যাচাইয়ের অপেক্ষায়। অনুমোদন হলেই reward পাবেন।',
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(Icons.shield_outlined, color: AppColors.green, size: 18),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'আপনার কাজ CART3R-এর সঙ্গে ১০০% নিরাপদ ও সুরক্ষিত।',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InstructionLine extends StatelessWidget {
  final String text;
  const _InstructionLine(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, color: AppColors.green, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
