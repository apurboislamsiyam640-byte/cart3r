import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/task_model.dart';
import '../services/api_service.dart';
import '../widgets/common_widgets.dart';

/// Admin: create a Data Entry task. The admin pastes a Google Sheets or
/// Google Forms link; once saved, the task is published to all users'
/// dashboards. Users open the link from Task Details, do the work, submit,
/// and the admin approves/rejects the submission (reward is server-side).
class AdminTaskCreateScreen extends StatefulWidget {
  /// When set, the screen edits this task instead of creating one.
  final AppTask? existing;
  const AdminTaskCreateScreen({super.key, this.existing});

  @override
  State<AdminTaskCreateScreen> createState() => _AdminTaskCreateScreenState();
}

class _AdminTaskCreateScreenState extends State<AdminTaskCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _workUrl = TextEditingController();
  final _instructions = TextEditingController();
  final _reward = TextEditingController(text: '10');
  final _minutes = TextEditingController(text: '15');
  DateTime? _deadline;
  bool _saving = false;
  TaskCategory _category = TaskCategory.dataEntry;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _title.text = e.title;
      _description.text = e.description;
      _workUrl.text = e.workUrl;
      _instructions.text = e.instructions;
      _reward.text = e.reward.toStringAsFixed(e.reward % 1 == 0 ? 0 : 2);
      _minutes.text = '${e.estimatedMinutes}';
      _category = e.category;
      _imageData = e.imageData;
      _deadline = e.deadline;
    }
  }
  String? _imageData;
  bool _picking = false;

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _workUrl,
      _instructions,
      _reward,
      _minutes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final picked =
          await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final raw = await picked.readAsBytes();
      final processed = _processImage(raw);
      if (processed == null) {
        if (mounted) {
          showMessage(context, 'এই ছবিটি ব্যবহার করা যাচ্ছে না। অন্য একটি ছবি বেছে নিন।',
              error: true);
        }
        return;
      }
      if (mounted) setState(() => _imageData = processed);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'ছবি বেছে নেওয়া যায়নি। আবার চেষ্টা করুন।',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Same downscale pipeline as the banner form: max width 1080,
  /// re-encode as JPEG under the server's 800 KB cap. Null when the
  /// bytes are not a decodable image.
  String? _processImage(Uint8List raw) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    var out = decoded;
    if (out.width > 1080) out = img.copyResize(out, width: 1080);
    for (final quality in [85, 70, 55, 40]) {
      final bytes = img.encodeJpg(out, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    final smaller = img.copyResize(out, width: 720);
    for (final quality in [70, 55, 40]) {
      final bytes = img.encodeJpg(smaller, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    return base64Encode(img.encodeJpg(smaller, quality: 30));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (widget.existing != null) {
        await context.read<ApiService>().adminUpdateTask(widget.existing!.id, {
          'title': _title.text.trim(),
          'description': _description.text.trim(),
          'category': _category.apiName,
          'workUrl': _workUrl.text.trim(),
          'reward': double.parse(_reward.text.trim()),
          'estimatedMinutes': int.tryParse(_minutes.text.trim()) ?? 0,
          'instructions': _instructions.text.trim(),
          if (_deadline != null) 'deadline': _deadline!.toIso8601String(),
          'imageData': _imageData,
        });
        if (mounted) {
          final lang = context.read<LanguageController>();
          showMessage(context, lang.t('টাস্ক আপডেট হয়েছে।', 'Task updated.'));
          Navigator.of(context).pop(true);
        }
        return;
      }
      await context.read<ApiService>().adminCreateTask(
            title: _title.text.trim(),
            description: _description.text.trim(),
            workUrl: _workUrl.text.trim(),
            reward: double.parse(_reward.text.trim()),
            estimatedMinutes: int.tryParse(_minutes.text.trim()) ?? 0,
            instructions: _instructions.text.trim(),
            deadline: _deadline,
            category: _category.apiName,
            imageData: _imageData,
          );
      if (mounted) {
        final lang = context.read<LanguageController>();
        showMessage(
            context,
            lang.t('টাস্ক তৈরি করা হয়েছে এবং প্রকাশিত হয়েছে।',
                'The task has been created and published.'));
        Navigator.of(context).pop();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(widget.existing == null ? lang.t('নতুন টাস্ক তৈরি', 'Create New Task') : lang.t('টাস্ক এডিট', 'Edit Task'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: InputDecoration(
                      labelText: lang.t('টাস্কের নাম', 'Task Title')),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? lang.t('টাস্কের নাম লিখুন', 'Please enter a task title')
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  maxLines: 2,
                  decoration: InputDecoration(
                      labelText: lang.t('টাস্কের বিবরণ', 'Task Description')),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? lang.t('টাস্কের বিবরণ লিখুন',
                          'Please enter a task description')
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<TaskCategory>(
                  value: _category,
                  decoration: InputDecoration(
                      labelText: lang.t('টাস্কের ধরন', 'Task Category')),
                  items: [
                    for (final c in TaskCategory.values)
                      DropdownMenuItem(value: c, child: Text(c.labelBn)),
                  ],
                  onChanged: (v) =>
                      setState(() => _category = v ?? TaskCategory.dataEntry),
                ),
                const SizedBox(height: 6),
                Text(
                  lang.t(
                      'Facebook / YouTube / Instagram / WhatsApp / Gmail বেছে দিলে ওই ধরনের টাস্ক সবার টাস্ক তালিকায় চালু হয়ে যাবে (Coming Soon সরে যাবে)।',
                      'Choosing Facebook / YouTube / Instagram / WhatsApp / Gmail publishes the task under that type in everyone\'s task list (its Coming Soon row disappears).'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _workUrl,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: lang.t('কাজের লিংক', 'Work Link'),
                    hintText: 'https://...',
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (value.isNotEmpty && !value.startsWith('http')) {
                      return lang.t('সঠিক লিংক দিন', 'Please enter a valid link');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  lang.t(
                      'ইউজার এই লিংক খুলে কাজটি করবে। লিংকটি যেন সবাই খুলতে পারে এমনভাবে শেয়ার করুন। সেভ করা মাত্রই টাস্কটি সব ইউজারের টাস্ক তালিকায় দেখা যাবে।',
                      'Users open this link to do the work. Share it so everyone can open it. As soon as you save, the task appears in every user\'s task list.'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _instructions,
                  maxLines: 3,
                  decoration: InputDecoration(
                      labelText:
                          lang.t('টাস্কের নির্দেশনা', 'Task Instructions')),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _reward,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'Reward (৳)'),
                        validator: (v) =>
                            double.tryParse((v ?? '').trim()) == null
                                ? lang.t('টাকার পরিমাণ লিখুন',
                                    'Please enter the reward amount')
                                : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _minutes,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: lang.t('আনুমানিক সময় (মিনিট)',
                                'Estimated Time (minutes)')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_imageData != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(base64Decode(_imageData!),
                        height: 160, width: double.infinity, fit: BoxFit.cover),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _imageData = null),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: Text(lang.t('ছবি সরান', 'Remove image')),
                    ),
                  ),
                ] else
                  OutlinedButton.icon(
                    onPressed: _picking ? null : _pickImage,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(_picking
                        ? lang.t('ছবি তৈরি হচ্ছে...', 'Preparing image...')
                        : lang.t('টাস্কের ছবি যোগ করুন (ঐচ্ছিক)',
                            'Add a task image (optional)')),
                  ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime.now(),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365)),
                      initialDate: _deadline ??
                          DateTime.now().add(const Duration(days: 7)),
                    );
                    if (picked != null) {
                      setState(() => _deadline = picked);
                    }
                  },
                  icon: const Icon(Icons.event),
                  label: Text(_deadline == null
                      ? lang.t(
                          'শেষ তারিখ বেছে নিন (ঐচ্ছিক)', 'Choose a deadline (optional)')
                      : 'Deadline: ${_deadline!.day}/${_deadline!.month}/${_deadline!.year}'),
                ),
                const SizedBox(height: 22),
                GradientButton(
                  label: widget.existing == null
                      ? lang.t('টাস্ক তৈরি করে প্রকাশ করুন', 'Create & Publish Task')
                      : lang.t('পরিবর্তন সেভ করুন', 'Save Changes'),
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
