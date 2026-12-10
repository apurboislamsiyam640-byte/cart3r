import 'package:flutter/material.dart';
import '../models/json_num.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: task submission review. Submissions arrive oldest-first (serial
/// order) with the submitter's name, permanent User ID and WhatsApp joined
/// in by the server. Approve is the only action that pays the task reward
/// (server-side, atomic); Reject sends the user back to redo the task.
class AdminSubmissionsScreen extends StatefulWidget {
  const AdminSubmissionsScreen({super.key});

  @override
  State<AdminSubmissionsScreen> createState() => _AdminSubmissionsScreenState();
}

class _AdminSubmissionsScreenState extends State<AdminSubmissionsScreen> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  String? _error;
  String _status = 'submitted'; // submitted | approved | rejected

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
      final items =
          await context.read<ApiService>().adminSubmissions(status: _status);
      if (mounted) {
        setState(() {
          _items = items;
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

  static String _str(Map<String, dynamic> m, List<String> keys) {
    for (final k in keys) {
      final v = m[k];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString();
    }
    return '';
  }

  static String _dateTime(dynamic v) {
    if (v == null) return '';
    final d = DateTime.tryParse(v.toString());
    if (d == null) return '';
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)}/${l.year} • ${two(l.hour)}:${two(l.minute)}';
  }

  Future<void> _approve(Map<String, dynamic> s) async {
    final name = _str(s, ['userName', 'user_name']);
    final rewardPaisa = toIntOrNull(s['taskRewardPaisa']) ??
        toIntOrNull(s['task_reward_paisa']);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: const Text('সাবমিশন Approve করবেন?'),
        content: Text(
          '${name.isEmpty ? 'ইউজার' : name} • ${_str(s, ['taskTitle', 'task_title'])}\n\n'
          '${rewardPaisa != null ? 'Approve করলে ইউজারের ওয়ালেটে ${formatTaka(rewardPaisa / 100)} যোগ হবে। এই টাকা একবারই দেওয়া যাবে।' : 'Approve করলে টাস্কের পুরস্কার ইউজারের ওয়ালেটে যোগ হবে।'}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('না')),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('হ্যাঁ, Approve করুন')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<ApiService>()
          .adminApproveSubmission(s['id'].toString());
      if (mounted) {
        showMessage(context, 'সাবমিশন Approve করা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _reject(Map<String, dynamic> s) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: const Text('সাবমিশন Reject করবেন?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_str(s, ['userName', 'user_name'])} • ${_str(s, ['taskTitle', 'task_title'])}\n'
              'Reject করলে কোনো টাকা দেওয়া হবে না; ইউজার আবার টাস্কটি করতে পারবে।',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'কারণ (ঐচ্ছিক)',
                hintText: 'যেমন: তথ্য ভুল হয়েছে, আবার পূরণ করুন',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('বাতিল')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Reject করুন'),
          ),
        ],
      ),
    );
    if (note == null || !mounted) return;
    try {
      await context
          .read<ApiService>()
          .adminRejectSubmission(s['id'].toString(), reviewNote: note);
      if (mounted) {
        showMessage(context, 'সাবমিশন Reject করা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _openProof(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      showMessage(context, 'লিংকটি খোলা যাচ্ছে না।', error: true);
    }
  }

  Widget _chip(String value, String label) {
    final selected = _status == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () {
          setState(() => _status = value);
          _load();
        },
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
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

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('টাস্ক সাবমিশন')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  _chip('submitted', 'পেন্ডিং'),
                  _chip('approved', 'Approve হয়েছে'),
                  _chip('rejected', 'Reject হয়েছে'),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off,
                          message: _error!,
                          onRetry: _load)
                      : _items.isEmpty
                          ? EmptyState(
                              icon: Icons.assignment_outlined,
                              message: _status == 'submitted'
                                  ? 'কোনো পেন্ডিং সাবমিশন নেই।'
                                  : 'এই অবস্থায় কোনো সাবমিশন নেই।')
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: _items.length,
                                itemBuilder: (context, i) =>
                                    _card(_items[i], i + 1),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> s, int serial) {
    final name = _str(s, ['userName', 'user_name']);
    final userNo = s['userNo'] ?? s['user_no'];
    final whatsapp = _str(s, ['userWhatsapp', 'user_whatsapp']);
    final taskTitle = _str(s, ['taskTitle', 'task_title']);
    final note = _str(s, ['submission_note']);
    final proof = _str(s, ['proof_url']);
    final reviewNote = _str(s, ['review_note']);
    final when = _dateTime(s['submitted_at'] ?? s['created_at']);
    final pending = _status == 'submitted';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Serial number in list order (oldest submission first).
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.primaryGradient,
                  ),
                  alignment: Alignment.center,
                  child: Text('$serial',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5)),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name.isEmpty ? 'ইউজার' : name,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        [
                          if (userNo != null) 'User ID: #$userNo',
                          if (whatsapp.isNotEmpty) 'WhatsApp: $whatsapp',
                        ].join(' • '),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: switch (_status) {
                    'approved' => 'Approved',
                    'rejected' => 'Rejected',
                    _ => 'পেন্ডিং',
                  },
                  color: _status == 'approved'
                      ? AppColors.green
                      : _status == 'rejected'
                          ? AppColors.danger
                          : AppColors.orange,
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text('টাস্ক: $taskTitle',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (when.isNotEmpty)
              Text('জমা: $when',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12.5)),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('নোট: $note',
                  style: const TextStyle(fontSize: 13, height: 1.4)),
            ],
            if (proof.isNotEmpty) ...[
              const SizedBox(height: 6),
              InkWell(
                onTap: () => _openProof(proof),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.link, size: 15, color: AppColors.electricBlue),
                    const SizedBox(width: 5),
                    Text('প্রমাণ দেখুন',
                        style: TextStyle(
                            color: AppColors.electricBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.underline)),
                  ],
                ),
              ),
            ],
            if (!pending && reviewNote.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('মন্তব্য: $reviewNote',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12.5)),
            ],
            if (pending) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppColors.successGradient,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ElevatedButton.icon(
                        onPressed: () => _approve(s),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                        ),
                        icon: const Icon(Icons.check, size: 18),
                        label: const Text('Approve'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _reject(s),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.danger),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.close,
                          size: 18, color: AppColors.danger),
                      label: const Text('Reject',
                          style: TextStyle(color: AppColors.danger)),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
