import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/task_model.dart';
import '../services/api_service.dart';
import '../services/sponsored_break.dart';
import '../theme/app_theme.dart';
import '../widgets/ad_banner.dart';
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
    final lang = context.read<LanguageController>();
    final url = widget.task.workUrl;
    if (url.isEmpty) {
      showMessage(
          context,
          lang.t('এই কাজটা শীঘ্রই চালু হবে, একটু অপেক্ষা করুন।',
              'This task will start soon, please wait a little.'));
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<ApiService>().startTask(widget.task.id);
      final uri = Uri.parse(url);
      final opened =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showMessage(
            context,
            lang.t('লিংকটি খোলা যাচ্ছে না।', 'The link could not be opened.'),
            error: true);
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
    final lang = context.read<LanguageController>();
    setState(() => _busy = true);
    var submitted = false;
    try {
      await context.read<ApiService>().submitTask(
            widget.task.id,
            note: _proofName == null
                ? null
                : lang.t('প্রমাণ: $_proofName', 'Proof: $_proofName'),
          );
      submitted = true;
      if (mounted) {
        setState(() => _status = 'submitted');
        showMessage(
            context,
            lang.t(
                'টাস্ক সফলভাবে জমা হয়েছে। Admin যাচাই করে অনুমোদন দিলে রিওয়ার্ড আপনার ওয়ালেটে যোগ হবে।',
                'Task submitted successfully. Once the admin reviews and approves it, the reward will be added to your wallet.'));
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Natural break point: a submission just completed. The sponsored
    // break (if the owner enabled it) may show now, subject to its daily
    // cap — it never blocks or changes the submission result.
    if (submitted && mounted) {
      await SponsoredBreak.maybeShow(context, trigger: 'task_submitted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final task = widget.task;
    final started = _status == 'started' || _status == 'submitted';
    final submitted = _status == 'submitted' ||
        _status == 'approved' ||
        _status == 'completed';

    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('টাস্কের বিবরণ', 'Task Details'))),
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
            if (task.hasImage) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(base64Decode(task.imageData!),
                    width: double.infinity, fit: BoxFit.cover),
              ),
            ],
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
                        Text(lang.t('রিওয়ার্ড', 'Reward'),
                            style:
                                const TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GlassCard(
                    child: Column(
                      children: [
                        Icon(Icons.schedule,
                            color: AppColors.electricBlue),
                        const SizedBox(height: 6),
                        Text(
                            lang.t('${task.estimatedMinutes} মিনিট',
                                '${task.estimatedMinutes} min'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(lang.t('আনুমানিক সময়', 'Estimated Time'),
                            style:
                                const TextStyle(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (task.deadline != null) ...[
              const SizedBox(height: 12),
              Text(
                lang.t(
                    'শেষ সময়: ${task.deadline!.day}/${task.deadline!.month}/${task.deadline!.year}',
                    'Deadline: ${task.deadline!.day}/${task.deadline!.month}/${task.deadline!.year}'),
                style: const TextStyle(color: AppColors.orange),
              ),
            ],
            const SizedBox(height: 18),
            Text(lang.t('নির্দেশনা', 'Instructions'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (task.instructions.isNotEmpty)
              Text(task.instructions)
            else ...[
              _InstructionLine(
                  lang.t('সব তথ্য সঠিকভাবে এন্ট্রি করুন',
                      'Enter all information accurately')),
              _InstructionLine(lang.t(
                  'কোনো ভুল বা ভুয়া তথ্য দেওয়া যাবে না',
                  'Do not provide false or fabricated information')),
              _InstructionLine(lang.t('কাজ শেষ হলে জমা দিন',
                  'Submit your work when finished')),
            ],
            if (task.submissionInstructions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(task.submissionInstructions,
                  style: const TextStyle(color: AppColors.textMuted)),
            ],
            const SizedBox(height: 20),
            // Visible labeled banner before work starts; collapses
            // when no code, never blocks the Start button below it.
            const AdSlotBanner(slot: 'task_details'),
            if (!started)
              GradientButton(
                label: task.workUrl.isEmpty ? lang.t('শীঘ্রই আসছে', 'Coming Soon') : lang.t('টাস্ক শুরু করুন', 'Start Task'),
                icon: Icons.arrow_forward,
                loading: _busy,
                onPressed: _busy ? null : _start,
              )
            else if (!submitted) ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickProof,
                icon: const Icon(Icons.attach_file),
                label: Text(_proofName ??
                    lang.t('প্রমাণ যোগ করুন (ঐচ্ছিক)', 'Add Proof (Optional)')),
              ),
              const SizedBox(height: 12),
              GradientButton(
                label: lang.t('টাস্ক জমা দিন', 'Submit Task'),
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
                            ? lang.t(
                                'টাস্ক অনুমোদিত হয়েছে। রিওয়ার্ড আপনার ওয়ালেটে যোগ হয়েছে।',
                                'Task approved. The reward has been added to your wallet.')
                            : lang.t(
                                'জমা দেওয়া হয়েছে — Admin-এর যাচাইয়ের অপেক্ষায় আছে। অনুমোদিত হলেই রিওয়ার্ড পাবেন।',
                                'Submitted — awaiting admin review. You will receive the reward once it is approved.'),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.shield_outlined,
                    color: AppColors.green, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    lang.t('আপনার কাজ ও তথ্য Data entry Homework-এ নিরাপদে সংরক্ষিত থাকে।',
                        'Your work and information are stored securely with Data entry Homework.'),
                    style: const TextStyle(
                        color: AppColors.textMuted, fontSize: 12.5),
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
