import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Permission Manager (Settings → পারমিশন ম্যানেজার).
///
/// Every permission is explained in big, clear Bengali BEFORE anything is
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

  String _statusBn(PermissionStatus? status) {
    if (status == null) return 'জানা যাচ্ছে...';
    if (status.isGranted) return 'Allowed';
    if (status.isPermanentlyDenied) return 'Not Allowed (সেটিংস থেকে দিন)';
    return 'Not Allowed';
  }

  Color _statusColor(PermissionStatus? status) =>
      (status?.isGranted ?? false) ? AppColors.green : AppColors.orange;

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('পারমিশন ম্যানেজার')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'কোন পারমিশন কেন লাগে — নিচে বড় করে বাংলায় বুঝিয়ে দেওয়া হলো। '
              'পারমিশন না দিলেও অ্যাপের বাকি সব ফিচার ঠিকই চলবে।',
              style: TextStyle(fontSize: 15, height: 1.5),
            ),
            const SizedBox(height: 16),
            _PermissionCard(
              icon: Icons.notifications_active_outlined,
              title: 'নোটিফিকেশন',
              explanation:
                  'নতুন টাস্ক এলে, টাস্ক অনুমোদন হলে, টাকা পেলে বা গুরুত্বপূর্ণ ঘোষণা থাকলে আপনাকে জানানোর জন্য।',
              statusLabel: _statusBn(_notification),
              statusColor: _statusColor(_notification),
              actionLabel: (_notification?.isGranted ?? false)
                  ? null
                  : 'Allow করুন',
              onAction: (_notification?.isGranted ?? false)
                  ? null
                  : () => _request(Permission.notification),
            ),
            _PermissionCard(
              icon: Icons.camera_alt_outlined,
              title: 'ক্যামেরা',
              explanation:
                  'আপনি চাইলে টাস্কের প্রমাণ হিসেবে ছবি তোলার জন্য। শুধু তখনই চাওয়া হবে, যখন আপনি নিজে ছবি তুলতে যাবেন।',
              statusLabel: _statusBn(_camera),
              statusColor: _statusColor(_camera),
              actionLabel:
                  (_camera?.isGranted ?? false) ? null : 'Allow করুন',
              onAction: (_camera?.isGranted ?? false)
                  ? null
                  : () => _request(Permission.camera),
            ),
            _PermissionCard(
              icon: Icons.folder_open_outlined,
              title: 'ফাইল আপলোড',
              explanation:
                  'টাস্কের প্রমাণ হিসেবে ছবি বা ডকুমেন্ট যোগ করার জন্য Android-এর নিজস্ব ফাইল বাছাই ব্যবস্থা ব্যবহার করা হয়। এর জন্য আলাদা কোনো পারমিশন লাগে না — আপনি নিজে যে ফাইলটি বেছে দেবেন, শুধু সেটাই ব্যবহৃত হবে।',
              statusLabel: 'Not Required (সিস্টেম পিকার)',
              statusColor: AppColors.green,
              actionLabel: 'ফাইল বেছে দেখুন',
              onAction: () async {
                final result = await FilePicker.platform.pickFiles();
                if (mounted && result != null && result.files.isNotEmpty) {
                  showMessage(
                      context, 'বেছে নেওয়া হয়েছে: ${result.files.single.name}');
                }
              },
            ),
            const _PermissionCard(
              icon: Icons.public,
              title: 'ইন্টারনেট',
              explanation:
                  'লগইন, টাস্ক, Google Sheets এবং সার্ভারের সঙ্গে যোগাযোগের জন্য। এটি অ্যাপের সঙ্গেই থাকে, আলাদা করে Allow করতে হয় না।',
              statusLabel: 'Allowed',
              statusColor: AppColors.green,
            ),
            const _PermissionCard(
              icon: Icons.location_off_outlined,
              title: 'লোকেশন',
              explanation:
                  'এই অ্যাপে লোকেশন ট্র্যাকিংয়ের কোনো প্রয়োজন নেই। তাই লোকেশন পারমিশন কখনোই চাওয়া হবে না — সবসময় বন্ধ থাকবে।',
              statusLabel: 'Not Required',
              statusColor: AppColors.green,
            ),
            const SizedBox(height: 6),
            const GlassCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: AppColors.green),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'নিরাপত্তা প্রতিশ্রুতি: এই অ্যাপ আপনার SMS পড়ে না, সংগ্রহ করে না এবং কোথাও পাঠায় না। '
                      'কোনো গোপন ব্যাকগ্রাউন্ড মনিটরিং, Accessibility Service বা Device Admin পারমিশন এই অ্যাপে নেই।',
                      style: TextStyle(height: 1.5),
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
