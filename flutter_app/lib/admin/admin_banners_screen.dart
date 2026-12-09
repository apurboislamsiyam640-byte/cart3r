import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/banner_item.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Admin: sliding banner / notice management.
///
/// The owner can add as many banners as he likes. Each has an image, a
/// notice text, a link (+ optional button label) and an optional lifetime
/// in hours — when the time runs out the banner disappears from users'
/// Home screens by itself (the server stops sending it). Banners can also
/// be hidden/shown without deleting, or deleted outright.
class AdminBannersScreen extends StatefulWidget {
  const AdminBannersScreen({super.key});

  @override
  State<AdminBannersScreen> createState() => _AdminBannersScreenState();
}

class _AdminBannersScreenState extends State<AdminBannersScreen> {
  List<BannerItem> _banners = const [];
  bool _loading = true;
  String? _error;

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
      final list = await context.read<ApiService>().adminBanners();
      if (mounted) {
        setState(() {
          _banners = list;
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

  String _expiryLabel(BannerItem b) {
    if (b.expired) return 'মেয়াদ শেষ';
    final exp = b.expiresAt;
    if (exp == null) return 'সবসময়';
    final diff = exp.difference(DateTime.now());
    if (diff.isNegative) return 'মেয়াদ শেষ';
    if (diff.inDays >= 1) return 'আরও ${diff.inDays} দিন বাকি';
    if (diff.inHours >= 1) return 'আরও ${diff.inHours} ঘণ্টা বাকি';
    return 'আরও ${diff.inMinutes} মিনিট বাকি';
  }

  Future<void> _toggleActive(BannerItem b, bool value) async {
    try {
      await context
          .read<ApiService>()
          .adminSetBannerActive(b.id, isActive: value);
      if (mounted) _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _delete(BannerItem b) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: const Text('ব্যানার মুছবেন?'),
        content: const Text('এই ব্যানারটি স্থায়ীভাবে মুছে যাবে।'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('না')),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('মুছে ফেলুন')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<ApiService>().adminDeleteBanner(b.id);
      if (mounted) {
        showMessage(context, 'ব্যানার মুছে ফেলা হয়েছে।');
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => const AdminBannerCreateScreen()));
    if (created == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    return GradientScaffold(
      appBar: AppBar(title: const Text('ব্যানার নোটিশ')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: GradientButton(
                label: 'নতুন ব্যানার',
                icon: Icons.add,
                onPressed: _create,
              ),
            ),
            Expanded(
              child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? EmptyState(
                    icon: Icons.cloud_off, message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _banners.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 120),
                              EmptyState(
                                icon: Icons.view_carousel_outlined,
                                message:
                                    'এখনো কোনো ব্যানার নেই। "নতুন ব্যানার" চাপ দিয়ে প্রথম ব্যানারটি যোগ করুন।',
                              ),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _banners.length,
                            itemBuilder: (context, i) {
                              final b = _banners[i];
                              final bytes = b.imageBytes;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: GlassCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(10),
                                        child: bytes != null
                                            ? Image.memory(bytes,
                                                width: 96,
                                                height: 64,
                                                fit: BoxFit.cover)
                                            : Container(
                                                width: 96,
                                                height: 64,
                                                color: Colors.white
                                                    .withOpacity(0.06),
                                                child: const Icon(
                                                    Icons.image_not_supported,
                                                    color: AppColors.textMuted),
                                              ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              b.text.isEmpty
                                                  ? '(কোনো লেখা নেই)'
                                                  : b.text,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w700),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              _expiryLabel(b),
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: b.expired
                                                    ? AppColors.danger
                                                    : AppColors.textMuted,
                                              ),
                                            ),
                                            if (b.linkUrl.isNotEmpty)
                                              Text(
                                                b.linkUrl,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12,
                                                    color: AppColors.textMuted),
                                              ),
                                          ],
                                        ),
                                      ),
                                      Column(
                                        children: [
                                          Switch(
                                            value: b.isActive,
                                            onChanged: (v) =>
                                                _toggleActive(b, v),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline,
                                                color: AppColors.danger),
                                            onPressed: () => _delete(b),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Admin: the "নতুন ব্যানার" form. The photo is picked from the gallery,
/// downscaled on-device to max width 1080 and re-encoded as JPEG, stepping
/// the quality (and, if needed, the width) down until it is safely under
/// the server's 800 KB decoded cap — same approach as profile photos.
class AdminBannerCreateScreen extends StatefulWidget {
  const AdminBannerCreateScreen({super.key});

  @override
  State<AdminBannerCreateScreen> createState() =>
      _AdminBannerCreateScreenState();
}

class _AdminBannerCreateScreenState extends State<AdminBannerCreateScreen> {
  final _formKey = GlobalKey<FormState>();
  final _text = TextEditingController();
  final _linkUrl = TextEditingController();
  final _buttonText = TextEditingController();
  final _durationHours = TextEditingController();
  bool _saving = false;
  bool _picking = false;

  /// Base64 JPEG of the picked banner image (null = not picked yet).
  String? _imageData;

  @override
  void dispose() {
    _text.dispose();
    _linkUrl.dispose();
    _buttonText.dispose();
    _durationHours.dispose();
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

  /// Downscales to max width 1080 and re-encodes as JPEG, shrinking the
  /// quality (then the width) until safely under the server's 800 KB cap.
  /// Returns base64, or null when the bytes are not a decodable image.
  String? _processImage(Uint8List raw) {
    final decoded = img.decodeImage(raw);
    if (decoded == null) return null;
    var out = decoded;
    if (out.width > 1080) out = img.copyResize(out, width: 1080);
    for (final quality in [85, 70, 55, 40]) {
      final bytes = img.encodeJpg(out, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    // Still too large: shrink the width and try once more.
    final smaller = img.copyResize(out, width: 720);
    for (final quality in [70, 55, 40]) {
      final bytes = img.encodeJpg(smaller, quality: quality);
      if (bytes.length <= 750 * 1024) return base64Encode(bytes);
    }
    return base64Encode(img.encodeJpg(smaller, quality: 30));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_imageData == null) {
      showMessage(context, 'প্রথমে ব্যানারের ছবি বেছে নিন।', error: true);
      return;
    }
    final durationText = _durationHours.text.trim();
    setState(() => _saving = true);
    try {
      await context.read<ApiService>().adminCreateBanner(
            imageData: _imageData!,
            text: _text.text.trim(),
            linkUrl: _linkUrl.text.trim(),
            buttonText: _buttonText.text.trim(),
            durationHours:
                durationText.isEmpty ? null : double.tryParse(durationText),
          );
      if (!mounted) return;
      showMessage(context, 'ব্যানার যোগ হয়েছে!');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewBytes = _imageData == null
        ? null
        : () {
            try {
              return base64Decode(_imageData!);
            } catch (_) {
              return null;
            }
          }();
    return GradientScaffold(
      appBar: AppBar(title: const Text('নতুন ব্যানার')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ------------------------------------------------ image
                GestureDetector(
                  onTap: _picking ? null : _pickImage,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: 16 / 7,
                      child: previewBytes != null
                          ? Image.memory(previewBytes, fit: BoxFit.cover)
                          : Container(
                              color: Colors.white.withOpacity(0.06),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _picking
                                      ? const CircularProgressIndicator()
                                      : Icon(Icons.add_photo_alternate,
                                          size: 40,
                                          color: AppColors.electricBlue),
                                  const SizedBox(height: 8),
                                  const Text('ব্যানারের ছবি বেছে নিন',
                                      style: TextStyle(
                                          color: AppColors.textMuted)),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // ------------------------------------------------- text
                TextFormField(
                  controller: _text,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'নোটিশের লেখা',
                    prefixIcon: Icon(Icons.notes),
                  ),
                ),
                const SizedBox(height: 16),
                // ------------------------------------------------- link
                TextFormField(
                  controller: _linkUrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'লিংক (বাটনে চাপ দিলে খুলবে)',
                    hintText: 'https://...',
                    prefixIcon: Icon(Icons.link),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return null;
                    if (!s.startsWith('http://') &&
                        !s.startsWith('https://')) {
                      return 'লিংক http:// বা https:// দিয়ে শুরু হতে হবে';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                // ------------------------------------------- button label
                TextFormField(
                  controller: _buttonText,
                  decoration: const InputDecoration(
                    labelText: 'বাটনের লেখা (না দিলে "খুলুন")',
                    hintText: 'খুলুন',
                    prefixIcon: Icon(Icons.smart_button_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                // ---------------------------------------------- duration
                TextFormField(
                  controller: _durationHours,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'কত ঘণ্টা দেখাবে (খালি = সবসময়)',
                    hintText: 'যেমন: 6',
                    prefixIcon: Icon(Icons.timer_outlined),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return null;
                    final n = double.tryParse(s);
                    if (n == null || n <= 0) {
                      return 'সঠিক সংখ্যা দিন (যেমন: 6)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                GradientButton(
                  label: 'ব্যানার যোগ করুন',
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
