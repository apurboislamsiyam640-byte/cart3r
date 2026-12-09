import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../widgets/common_widgets.dart';

/// Admin: create a Data Entry task. The admin pastes a Google Sheets or
/// Google Forms link; once saved, the task is published to all users'
/// dashboards. Users open the link from Task Details, do the work, submit,
/// and the admin approves/rejects the submission (reward is server-side).
class AdminTaskCreateScreen extends StatefulWidget {
  const AdminTaskCreateScreen({super.key});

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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminCreateTask(
            title: _title.text.trim(),
            description: _description.text.trim(),
            workUrl: _workUrl.text.trim(),
            reward: double.parse(_reward.text.trim()),
            estimatedMinutes: int.tryParse(_minutes.text.trim()) ?? 0,
            instructions: _instructions.text.trim(),
            deadline: _deadline,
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
      appBar: AppBar(title: Text(lang.t('নতুন টাস্ক তৈরি', 'Create New Task'))),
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
                TextFormField(
                  controller: _workUrl,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: lang.t('Google Sheets / Forms লিংক',
                        'Google Sheets / Forms Link'),
                    hintText: 'https://docs.google.com/...',
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    if (!value.startsWith('http')) {
                      return lang.t('সঠিক লিংক দিন', 'Please enter a valid link');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  lang.t(
                      'লিংকটির শেয়ারিং সেটিং এমনভাবে রাখুন যাতে সব ইউজার এটি খুলতে পারেন। সেভ করা মাত্রই টাস্কটি সব ইউজারের ড্যাশবোর্ডে দেখা যাবে।',
                      'Set the link\'s sharing settings so that all users can open it. As soon as you save, the task will appear on every user\'s dashboard.'),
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
                  label: lang.t('টাস্ক তৈরি করে প্রকাশ করুন',
                      'Create & Publish Task'),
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
