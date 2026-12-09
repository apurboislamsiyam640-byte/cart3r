import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Edit Profile: change the full name and the profile photo.
///
/// The photo is picked from the gallery, downscaled on-device to at most
/// 512x512 JPEG (~80% quality) and sent to the server as base64 — the
/// server stores it in the database (serverless has no durable file
/// storage) and caps the decoded size at 300 KB.
///
/// The User ID (server-assigned sequential number) is shown read-only:
/// it is permanent and can never be changed.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  bool _loading = false;
  bool _picking = false;

  /// Base64 JPEG of a newly picked photo (null = photo unchanged).
  String? _newAvatarData;

  @override
  void initState() {
    super.initState();
    _name.text = context.read<AuthProvider>().user?.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Uint8List? _decodeAvatar(String? data) {
    if (data == null || data.isEmpty) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickPhoto() async {
    final lang = context.read<LanguageController>();
    setState(() => _picking = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
      );
      if (picked == null) return;
      final raw = await picked.readAsBytes();
      final processed = _processImage(raw);
      if (processed == null) {
        if (mounted) {
          showMessage(
              context,
              lang.t('এই ছবিটি ব্যবহার করা যাচ্ছে না। অন্য একটি ছবি বেছে নিন।',
                  'This photo could not be used. Please choose another one.'),
              error: true);
        }
        return;
      }
      if (mounted) setState(() => _newAvatarData = processed);
    } catch (_) {
      if (mounted) {
        showMessage(
            context,
            lang.t('ছবি বেছে নেওয়া যায়নি। আবার চেষ্টা করুন।',
                'Could not pick the photo. Please try again.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Downscales to fit within 512x512 and re-encodes as JPEG, shrinking the
  /// quality until the decoded size is safely under the server's 300 KB cap.
  /// Returns base64, or null when the bytes are not a decodable image.
  String? _processImage(Uint8List raw) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    var out = decoded;
    if (out.width > 512 || out.height > 512) {
      out = out.width >= out.height
          ? img.copyResize(out, width: 512)
          : img.copyResize(out, height: 512);
    }
    for (final quality in [80, 60, 40]) {
      final bytes = img.encodeJpg(out, quality: quality);
      if (bytes.length <= 280 * 1024) return base64Encode(bytes);
    }
    return base64Encode(img.encodeJpg(out, quality: 25));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final lang = context.read<LanguageController>();
    final auth = context.read<AuthProvider>();
    final newName = _name.text.trim();
    final nameChanged = newName != (auth.user?.name ?? '');
    if (!nameChanged && _newAvatarData == null) {
      showMessage(
          context,
          lang.t('কোনো পরিবর্তন করা হয়নি।', 'Nothing was changed.'));
      return;
    }
    setState(() => _loading = true);
    try {
      await auth.updateProfile(
        name: nameChanged ? newName : null,
        avatarData: _newAvatarData,
      );
      if (!mounted) return;
      showMessage(
          context,
          lang.t('প্রোফাইল সংরক্ষণ করা হয়েছে!',
              'Your profile has been saved!'));
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final user = context.watch<AuthProvider>().user;
    final previewBytes =
        _decodeAvatar(_newAvatarData) ?? _decodeAvatar(user?.avatarData);
    final initial = (user?.name.isNotEmpty ?? false)
        ? user!.name.trim()[0].toUpperCase()
        : 'C';

    return GradientScaffold(
      appBar: AppBar(
          title: Text(lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 8),
                // ------------------------------------------------ photo
                Center(
                  child: GestureDetector(
                    onTap: _picking ? null : _pickPhoto,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 110,
                          height: 110,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: AppColors.balanceGradient,
                            border: Border.all(
                                color: AppColors.electricBlue, width: 2),
                          ),
                          child: ClipOval(
                            child: previewBytes != null
                                ? Image.memory(previewBytes,
                                    fit: BoxFit.cover,
                                    width: 110,
                                    height: 110)
                                : Center(
                                    child: Text(initial,
                                        style: const TextStyle(
                                            fontSize: 42,
                                            fontWeight: FontWeight.w900)),
                                  ),
                          ),
                        ),
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppColors.primaryGradient,
                              border: Border.all(
                                  color: AppColors.navy, width: 2),
                            ),
                            child: _picking
                                ? const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.camera_alt,
                                    size: 16, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    lang.t('ছবি বদলাতে উপরের ছবিতে চাপ দিন',
                        'Tap the photo above to change it'),
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ),
                const SizedBox(height: 24),
                // ------------------------------------------- user id (locked)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.10)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline,
                          color: AppColors.textMuted, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${lang.t('ইউজার আইডি', 'User ID')}: '
                              '#${user?.userNo ?? '—'}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              lang.t('এটি বদলানো যাবে না',
                                  'This cannot be changed'),
                              style: const TextStyle(
                                  color: AppColors.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                // ---------------------------------------------------- name
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: lang.t('পুরো নাম', 'Full Name'),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.length < 2 || s.length > 60) {
                      return lang.t('নাম ২ থেকে ৬০ অক্ষরের মধ্যে হতে হবে',
                          'Name must be between 2 and 60 characters');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                GradientButton(
                  label: lang.t('সংরক্ষণ করুন', 'Save Changes'),
                  loading: _loading,
                  onPressed: _loading ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
