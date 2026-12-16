import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../profile/profile_api.dart';
import '../profile/profile_cover.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/image_picker_helper.dart';

/// Edit Profile: full name, profile photo, cover photo, bio and About
/// — everything shown on the Facebook-like public profile page.
///
/// The profile photo is picked from the gallery, downscaled on-device
/// to at most 512x512 JPEG (~80% quality) and sent to the server as
/// base64 — the server stores it in the database (serverless has no
/// durable file storage) and caps the decoded size at 300 KB. The
/// cover photo goes through the shared ImagePickerHelper (max width
/// 1080, JPEG stepped down under the server's 800 KB cap).
///
/// Saves go through PATCH /users/me/profile with only the changed
/// fields (an explicit `coverData: null` removes the cover).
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
  final _bio = TextEditingController();
  final _about = TextEditingController();
  bool _loading = false;
  bool _picking = false;
  bool _pickingCover = false;

  /// True while the current bio/about/cover are fetched from
  /// GET /users/:id/profile (the AppUser copy may not carry them yet).
  bool _profileLoading = true;

  /// Base64 JPEG of a newly picked photo (null = photo unchanged).
  String? _newAvatarData;

  /// Values as loaded from the server; Save diffs against these so
  /// only changed fields are sent.
  String _initialBio = '';
  String _initialAbout = '';
  String? _initialCoverData;

  /// Cover edit state: [_coverChanged] false = untouched; true with a
  /// null [_coverValue] = remove the cover; true with data = new cover.
  bool _coverChanged = false;
  String? _coverValue;

  /// The user typed before the fetch landed — never overwrite their text.
  bool _bioTouched = false;
  bool _aboutTouched = false;

  String? get _coverPreview => _coverChanged ? _coverValue : _initialCoverData;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().user;
    _name.text = user?.name ?? '';
    // Instant values if /auth/me carried them; the fetch below refreshes.
    _initialBio = user?.bio ?? '';
    _initialAbout = user?.about ?? '';
    _initialCoverData = user?.coverData;
    _bio.text = _initialBio;
    _about.text = _initialAbout;
    _loadOwnProfile();
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _about.dispose();
    super.dispose();
  }

  /// Fetch my current bio/about/cover. Failure is non-fatal: the fields
  /// keep whatever AppUser already had and Save still works.
  Future<void> _loadOwnProfile() async {
    final userId = context.read<AuthProvider>().user?.id ?? '';
    if (userId.isEmpty) {
      if (mounted) setState(() => _profileLoading = false);
      return;
    }
    try {
      final page = await ProfileApi(context.read<ApiService>()).profile(userId);
      if (!mounted) return;
      setState(() {
        _initialBio = page.profile.bio;
        _initialAbout = page.profile.about;
        _initialCoverData = page.profile.coverData;
        if (!_bioTouched) _bio.text = _initialBio;
        if (!_aboutTouched) _about.text = _initialAbout;
        _profileLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _profileLoading = false);
    }
  }

  Uint8List? _decodeAvatar(String? data) {
    if (data == null || data.isEmpty) return null;
    try {
      return base64Decode(data);
    } catch (_) {
      return null;
    }
  }

  /// Pick the profile photo through the same shared helper as the
  /// cover (ImagePickerHelper — the reliable gallery path), then
  /// downscale to the avatar size/cap before previewing.
  Future<void> _pickPhoto() async {
    final lang = context.read<LanguageController>();
    setState(() => _picking = true);
    try {
      final picked = await ImagePickerHelper.pickJpegBase64();
      if (picked == null) return; // user cancelled
      final processed = _processImage(base64Decode(picked));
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
    } on FormatException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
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

  /// Pick a cover photo through the shared helper: downscaled to max
  /// width 1080 and JPEG-encoded under the server's 800 KB cap.
  Future<void> _pickCover() async {
    final lang = context.read<LanguageController>();
    setState(() => _pickingCover = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) {
        setState(() {
          _coverChanged = true;
          _coverValue = data;
        });
      }
    } on FormatException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showMessage(
            context,
            lang.t('ছবি বেছে নেওয়া যায়নি। আবার চেষ্টা করুন।',
                'Could not pick the photo. Please try again.'),
            error: true);
      }
    } finally {
      if (mounted) setState(() => _pickingCover = false);
    }
  }

  void _removeCover() {
    setState(() {
      _coverChanged = true;
      _coverValue = null;
    });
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
    final newBio = _bio.text.trim();
    final newAbout = _about.text.trim();
    final bioChanged = newBio != _initialBio.trim();
    final aboutChanged = newAbout != _initialAbout.trim();
    final coverChanged = _coverChanged && _coverValue != _initialCoverData;
    final changes = <String, dynamic>{
      if (nameChanged) 'name': newName,
      if (_newAvatarData != null) 'avatarData': _newAvatarData,
      if (bioChanged) 'bio': newBio,
      if (aboutChanged) 'about': newAbout,
      // Explicit null removes the cover server-side.
      if (coverChanged) 'coverData': _coverValue,
    };
    if (changes.isEmpty) {
      showMessage(
          context, lang.t('কোনো পরিবর্তন করা হয়নি।', 'Nothing was changed.'));
      return;
    }
    setState(() => _loading = true);
    try {
      final saved =
          await ProfileApi(context.read<ApiService>()).updateMyProfile(changes);
      if (!mounted) return;
      // Mirror the save into the in-memory user so My Profile, the feed
      // composer etc. show it at once. Fields that were not edited keep
      // their local values (a partial profile answer can never wipe
      // them); edited fields prefer the server's returned value.
      auth.applyProfileUpdate(
        name:
            nameChanged ? (saved.name.isNotEmpty ? saved.name : newName) : null,
        avatarData: _newAvatarData == null
            ? null
            : (saved.avatarData ?? _newAvatarData),
        coverData: coverChanged ? (saved.coverData ?? _coverValue) : null,
        clearCover: coverChanged && _coverValue == null,
        bio: bioChanged ? saved.bio : null,
        about: aboutChanged ? saved.about : null,
      );
      showMessage(
          context,
          lang.t(
              'প্রোফাইল সংরক্ষণ করা হয়েছে!', 'Your profile has been saved!'));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        showMessage(
            context,
            lang.t('কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।',
                'Something went wrong. Please try again.'),
            error: true);
      }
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
      appBar: AppBar(title: Text(lang.t('প্রোফাইল সম্পাদনা', 'Edit Profile'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ------------------------------------- cover + photo
                // Cover banner with the avatar overlapping it, exactly
                // like the public profile header.
                // The stack CONTAINS the whole avatar (cover 150 +
                // overlap 55 = 205 tall, avatar pinned to the bottom),
                // so the photo is fully inside the hit-test area —
                // the old bottom:-55 overflow could be clipped and
                // taps on the photo did nothing.
                SizedBox(
                  height: 205,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      ProfileCover(
                        coverData: _coverPreview,
                        height: 150,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      Positioned(
                        right: 10,
                        top: 10,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CoverActionButton(
                              icon: Icons.photo_camera_outlined,
                              label: lang.t('কভার বদলান', 'Change cover'),
                              loading: _pickingCover,
                              onTap: _pickingCover ? null : _pickCover,
                            ),
                            if (_coverPreview != null) ...[
                              const SizedBox(width: 8),
                              _CoverActionButton(
                                icon: Icons.delete_outline,
                                label: lang.t('মুছুন', 'Remove'),
                                danger: true,
                                onTap: _pickingCover ? null : _removeCover,
                              ),
                            ],
                          ],
                        ),
                      ),
                      Positioned(
                        bottom: 0,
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
                                              strokeWidth: 2,
                                              color: Colors.white),
                                        )
                                      : const Icon(Icons.camera_alt,
                                          size: 16, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Explicit, unmissable button — same action as tapping
                // the photo itself.
                Center(
                  child: OutlinedButton.icon(
                    onPressed: _picking ? null : _pickPhoto,
                    icon: _picking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(
                        lang.t('প্রোফাইল ছবি বদলান', 'Change profile photo')),
                  ),
                ),
                const SizedBox(height: 10),

                Center(
                  child: Text(
                    lang.t(
                        'ছবি বেছে নেওয়ার পর নিচের "সংরক্ষণ করুন" চাপ দিলে সেভ হবে',
                        'After picking a photo, tap Save below to keep it'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ),
                if (_profileLoading) ...[
                  const SizedBox(height: 14),
                  const LinearProgressIndicator(minHeight: 2),
                ],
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
                const SizedBox(height: 18),
                // ----------------------------------------------------- bio
                TextFormField(
                  controller: _bio,
                  maxLength: 150,
                  maxLines: 2,
                  minLines: 1,
                  onChanged: (_) => _bioTouched = true,
                  decoration: InputDecoration(
                    labelText: lang.t('বায়ো', 'Bio'),
                    hintText: lang.t('নিজের সম্পর্কে এক লাইনে লিখুন',
                        'One line about yourself'),
                    prefixIcon: const Icon(Icons.short_text_outlined),
                    // Counter stays visible (no counterText override):
                    // shows "x/150" under the field.
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().length > 150) {
                      return lang.t('বায়ো সর্বোচ্চ ১৫০ অক্ষরের হতে হবে',
                          'Bio must be at most 150 characters');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                // --------------------------------------------------- about
                TextFormField(
                  controller: _about,
                  maxLength: 1000,
                  maxLines: 5,
                  minLines: 3,
                  onChanged: (_) => _aboutTouched = true,
                  decoration: InputDecoration(
                    labelText: lang.t('সম্পর্কে (About)', 'About'),
                    hintText: lang.t('নিজের কাজ ও অভিজ্ঞতা সম্পর্কে লিখুন',
                        'Write about your work and experience'),
                    prefixIcon: const Icon(Icons.info_outline),
                    alignLabelWithHint: true,
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().length > 1000) {
                      return lang.t('About সর্বোচ্চ ১০০০ অক্ষরের হতে হবে',
                          'About must be at most 1000 characters');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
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

/// Small dark pill button overlaid on the cover preview
/// (Change cover / Remove).
class _CoverActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool loading;
  final bool danger;
  final VoidCallback? onTap;
  const _CoverActionButton({
    required this.icon,
    required this.label,
    this.loading = false,
    this.danger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(0.55),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withOpacity(0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            else
              Icon(icon,
                  size: 16, color: danger ? AppColors.danger : Colors.white),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
