import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Permission Manager (Settings → Permission Manager).
///
/// Every permission is explained in clear language BEFORE anything is
/// requested, and each is asked for only when it is actually needed.
/// The app works without any of them (except internet, which is built in).
///
/// Used: Notification, Camera, system File Picker.
/// NOT used: Location (never), SMS (never — SMS is not read, collected or
/// forwarded by this app), Accessibility, Device Admin.
class PermissionManagerScreen extends StatefulWidget {
  const PermissionManagerScreen({super.key});

  @override
  State<PermissionManagerScreen> createState() =>
      _PermissionManagerScreenState();
}

class _PermissionManagerScreenState extends State<PermissionManagerScreen> {
  PermissionStatus? _notification;
  PermissionStatus? _camera;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final n = await Permission.notification.status;
    final c = await Permission.camera.status;
    if (mounted) {
      setState(() {
        _notification = n;
        _camera = c;
      });
    }
  }

  Future<void> _request(Permission permission) async {
    await permission.request();
    await _refresh();
  }

  String _statusLabel(LanguageController lang, PermissionStatus? status) {
    if (status == null) return lang.t('যাচাই করা হচ্ছে…', 'Checking…');
    if (status.isGranted) return lang.t('অনুমতি দেওয়া হয়েছে', 'Allowed');
    if (status.isPermanentlyDenied) {
      return lang.t('অনুমতি দেওয়া হয়নি (সেটিংস থেকে চালু করুন)',
          'Not allowed (enable it from Settings)');
    }
    return lang.t('অনুমতি দেওয়া হয়নি', 'Not Allowed');
  }

  Color _statusColor(PermissionStatus? status) =>
      (status?.isGranted ?? false) ? AppColors.green : AppColors.orange;

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('পারমিশন ম্যানেজার', 'Permission Manager'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              lang.t(
                  'কোন পারমিশন কেন প্রয়োজন — নিচে সহজ ও পরিষ্কার ভাষায় বুঝিয়ে দেওয়া হলো। কোনো পারমিশন না দিলেও অ্যাপের বাকি সব ফিচার স্বাভাবিকভাবে চলবে।',
                  'Why each permission is needed is explained below in clear language. The app\'s other features work normally even if you do not grant a permission.'),
              style: const TextStyle(fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 16),
            _PermissionCard(
              icon: Icons.notifications_active_outlined,
              title: lang.t('নোটিফিকেশন', 'Notifications'),
              explanation: lang.t(
                  'নতুন টাস্ক এলে, টাস্ক অনুমোদিত হলে, অর্থ প্রদান সম্পন্ন হলে কিংবা গুরুত্বপূর্ণ কোনো ঘোষণা থাকলে আপনাকে জানানোর জন্য এই পারমিশন প্রয়োজন।',
                  'This permission is used to notify you about new tasks, task approvals, completed payments and important announcements.'),
              statusLabel: _statusLabel(lang, _notification),
              statusColor: _statusColor(_notification),
              actionLabel: (_notification?.isGranted ?? false)
                  ? null
                  : lang.t('অনুমতি দিন', 'Allow'),
              onAction: (_notification?.isGranted ?? false)
                  ? null
                  : () => _request(Permission.notification),
            ),
            _PermissionCard(
              icon: Icons.camera_alt_outlined,
              title: lang.t('ক্যামেরা', 'Camera'),
              explanation: lang.t(
                  'টাস্কের প্রমাণ হিসেবে ছবি তুলতে চাইলে ক্যামেরা প্রয়োজন হয়। পারমিশনটি শুধু তখনই চাওয়া হবে, যখন আপনি নিজে ছবি তুলতে যাবেন।',
                  'The camera is needed only if you choose to take a photo as proof of your work. It is requested only at the moment you decide to take a photo.'),
              statusLabel: _statusLabel(lang, _camera),
              statusColor: _statusColor(_camera),
              actionLabel:
                  (_camera?.isGranted ?? false) ? null : lang.t('অনুমতি দিন', 'Allow'),
              onAction: (_camera?.isGranted ?? false)
                  ? null
                  : () => _request(Permission.camera),
            ),
            _PermissionCard(
              icon: Icons.folder_open_outlined,
              title: lang.t('ফাইল আপলোড', 'File Upload'),
              explanation: lang.t(
                  'টাস্কের প্রমাণ হিসেবে ছবি বা ডকুমেন্ট যোগ করতে Android-এর নিজস্ব ফাইল বাছাই ব্যবস্থা ব্যবহার করা হয়। এর জন্য আলাদা কোনো পারমিশন লাগে না — আপনি নিজে যে ফাইলটি বেছে দেবেন, শুধু সেটাই ব্যবহৃত হবে।',
                  'To attach a photo or document as proof of your work, the app uses Android\'s built-in file picker. No separate permission is required — only the file you personally select is used.'),
              statusLabel:
                  lang.t('প্রয়োজন নেই (সিস্টেম পিকার)', 'Not required (system picker)'),
              statusColor: AppColors.green,
              actionLabel: lang.t('ফাইল বেছে দেখুন', 'Try Choosing a File'),
              onAction: () async {
                final result = await FilePicker.platform.pickFiles();
                if (mounted && result != null && result.files.isNotEmpty) {
                  showMessage(
                      context,
                      lang.t('নির্বাচিত ফাইল: ${result.files.single.name}',
                          'Selected file: ${result.files.single.name}'));
                }
              },
            ),
            _PermissionCard(
              icon: Icons.public,
              title: lang.t('ইন্টারনেট', 'Internet'),
              explanation: lang.t(
                  'লগইন, টাস্ক, Google Sheets এবং সার্ভারের সঙ্গে যোগাযোগের জন্য ইন্টারনেট প্রয়োজন। এটি অ্যাপের সঙ্গে স্বয়ংক্রিয়ভাবে থাকে, আলাদাভাবে অনুমতি দিতে হয় না।',
                  'Internet access is required for sign-in, tasks, Google Sheets and communication with the server. It is included with the app and does not need a separate permission.'),
              statusLabel: lang.t('চালু আছে', 'Enabled'),
              statusColor: AppColors.green,
            ),
            _PermissionCard(
              icon: Icons.location_off_outlined,
              title: lang.t('লোকেশন', 'Location'),
              explanation: lang.t(
                  'এই অ্যাপে লোকেশন ট্র্যাকিংয়ের কোনো প্রয়োজন নেই। তাই লোকেশন পারমিশন কখনোই চাওয়া হবে না — এটি সবসময় বন্ধ থাকবে।',
                  'This app has no need to track your location, so location permission is never requested and always stays off.'),
              statusLabel: lang.t('প্রয়োজন নেই', 'Not Required'),
              statusColor: AppColors.green,
            ),
            const SizedBox(height: 6),
            GlassCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.shield_outlined, color: AppColors.green),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      lang.t(
                          'নিরাপত্তা প্রতিশ্রুতি: আপনার SMS কোনো সার্ভারে বা কোনো Admin-এর কাছে পাঠানো হয় না। SMS Active-এর Bot Token, Chat ID ও ইউজারনেম শুধু আপনার ফোনেই থাকে; Verify চাপলে শুধু আপনার নিজের Telegram বটে টেস্ট মেসেজ যায়। এই সংস্করণে অ্যাপ SMS পড়ে না বা ফরোয়ার্ড করে না। কোনো গোপন ব্যাকগ্রাউন্ড মনিটরিং, Accessibility Service বা Device Admin পারমিশন নেই।',
                          'Our security commitment: your SMS is not sent to any server or to any admin. The Bot Token, Chat ID and username in SMS Active stay only on your phone; tapping Verify sends only a test message to your own Telegram bot. This version does not read or forward SMS. It contains no hidden background monitoring, Accessibility Service or Device Admin permission.'),
                      style: const TextStyle(height: 1.5),
                    ),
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

class _PermissionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String explanation;
  final String statusLabel;
  final Color statusColor;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.explanation,
    required this.statusLabel,
    required this.statusColor,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.electricBlue, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w700)),
                ),
                StatusPill(label: statusLabel, color: statusColor),
              ],
            ),
            const SizedBox(height: 10),
            Text(explanation,
                style: const TextStyle(fontSize: 14.5, height: 1.5)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                    onPressed: onAction, child: Text(actionLabel!)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
