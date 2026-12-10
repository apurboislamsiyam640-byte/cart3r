import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/link_card.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/image_picker_helper.dart';

/// Admin: dashboard link cards. The owner adds a card (title + optional
/// image + link); it appears on every user's Home dashboard with a Start
/// button that opens the link. Each card has an on/off switch — changes
/// apply without an app update.
class AdminLinkCardsScreen extends StatefulWidget {
  const AdminLinkCardsScreen({super.key});

  @override
  State<AdminLinkCardsScreen> createState() => _AdminLinkCardsScreenState();
}

class _AdminLinkCardsScreenState extends State<AdminLinkCardsScreen> {
  List<LinkCard> _cards = const [];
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
      final list = await context.read<ApiService>().adminLinkCards();
      if (mounted) {
        setState(() {
          _cards = list;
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

  Future<void> _toggleActive(LinkCard card, bool value) async {
    try {
      await context
          .read<ApiService>()
          .adminUpdateLinkCard(card.id, isActive: value);
      if (mounted) _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _delete(LinkCard card) async {
    final lang = context.read<LanguageController>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(lang.t('কার্ড মুছবেন?', 'Delete this card?')),
        content: Text(lang.t('"${card.title}" কার্ডটি স্থায়ীভাবে মুছে যাবে।',
            'The card "${card.title}" will be permanently deleted.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(lang.t('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(lang.t('মুছে ফেলুন', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<ApiService>().adminDeleteLinkCard(card.id);
      if (mounted) {
        showMessage(
            context, lang.t('কার্ড মুছে ফেলা হয়েছে।', 'Card deleted.'));
        _load();
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _openForm([LinkCard? card]) async {
    final saved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => AdminLinkCardFormScreen(card: card)));
    if (saved == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('লিংক কার্ড', 'Link Cards'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: GradientButton(
                label: lang.t('নতুন লিংক কার্ড', 'New Link Card'),
                icon: Icons.add,
                onPressed: () => _openForm(),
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
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: _cards.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                    const SizedBox(height: 120),
                                    EmptyState(
                                      icon: Icons.link_outlined,
                                      message: lang.t(
                                          'এখনো কোনো লিংক কার্ড নেই। "নতুন লিংক কার্ড" চাপ দিয়ে প্রথমটি যোগ করুন — ছবি, শিরোনাম আর লিংক দিলেই সবার ড্যাশবোর্ডে দেখা যাবে।',
                                          'No link cards yet. Tap "New Link Card" to add the first one — image, title and link, and it appears on everyone\'s dashboard.'),
                                    ),
                                  ],
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.all(16),
                                  itemCount: _cards.length,
                                  itemBuilder: (context, i) {
                                    final card = _cards[i];
                                    final bytes = card.imageBytes;
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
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
                                                          Icons.link,
                                                          color: AppColors
                                                              .textMuted),
                                                    ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    card.title,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w700),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    card.url,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                        fontSize: 12,
                                                        color: AppColors
                                                            .textMuted),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    card.isActive
                                                        ? lang.t(
                                                            'চালু আছে — সবার ড্যাশবোর্ডে দেখা যাচ্ছে',
                                                            'On — visible on every dashboard')
                                                        : lang.t(
                                                            'বন্ধ আছে — কেউ দেখতে পাচ্ছে না',
                                                            'Off — hidden from users'),
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      color: card.isActive
                                                          ? AppColors.green
                                                          : AppColors.textMuted,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Column(
                                              children: [
                                                Switch(
                                                  value: card.isActive,
                                                  onChanged: (v) =>
                                                      _toggleActive(card, v),
                                                ),
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    IconButton(
                                                      icon: const Icon(
                                                          Icons.edit_outlined,
                                                          size: 20),
                                                      tooltip: lang.t(
                                                          'এডিট', 'Edit'),
                                                      onPressed: () =>
                                                          _openForm(card),
                                                    ),
                                                    IconButton(
                                                      icon: const Icon(
                                                          Icons.delete_outline,
                                                          color:
                                                              AppColors.danger,
                                                          size: 20),
                                                      tooltip: lang.t(
                                                          'মুছুন', 'Delete'),
                                                      onPressed: () =>
                                                          _delete(card),
                                                    ),
                                                  ],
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

/// Admin: add / edit one link card (image optional, title + link required).
class AdminLinkCardFormScreen extends StatefulWidget {
  final LinkCard? card;

  const AdminLinkCardFormScreen({super.key, this.card});

  @override
  State<AdminLinkCardFormScreen> createState() =>
      _AdminLinkCardFormScreenState();
}

class _AdminLinkCardFormScreenState extends State<AdminLinkCardFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _url;
  late final TextEditingController _sortOrder;
  bool _isActive = true;
  bool _saving = false;
  bool _picking = false;

  /// Base64 JPEG of the card image (null = no image).
  String? _imageData;

  /// True once the admin picked/removed an image in this form, so the
  /// update call knows to touch the stored image.
  bool _imageTouched = false;

  bool get _editing => widget.card != null;

  @override
  void initState() {
    super.initState();
    final card = widget.card;
    _title = TextEditingController(text: card?.title ?? '');
    _url = TextEditingController(text: card?.url ?? '');
    _sortOrder = TextEditingController(text: (card?.sortOrder ?? 0).toString());
    _isActive = card?.isActive ?? true;
    _imageData = card?.imageData;
  }

  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _sortOrder.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) {
        setState(() {
          _imageData = data;
          _imageTouched = true;
        });
      }
    } on FormatException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      if (mounted) {
        final lang = context.read<LanguageController>();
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final lang = context.read<LanguageController>();
    setState(() => _saving = true);
    try {
      final api = context.read<ApiService>();
      final sortOrder = int.tryParse(_sortOrder.text.trim()) ?? 0;
      if (_editing) {
        await api.adminUpdateLinkCard(
          widget.card!.id,
          title: _title.text.trim(),
          url: _url.text.trim(),
          touchImage: _imageTouched,
          imageData: _imageData,
          isActive: _isActive,
          sortOrder: sortOrder,
        );
      } else {
        await api.adminCreateLinkCard(
          title: _title.text.trim(),
          url: _url.text.trim(),
          imageData: _imageData,
          isActive: _isActive,
          sortOrder: sortOrder,
        );
      }
      if (!mounted) return;
      showMessage(
          context,
          _editing
              ? lang.t('কার্ড আপডেট হয়েছে!', 'Card updated!')
              : lang.t('কার্ড যোগ হয়েছে!', 'Card added!'));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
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
      appBar: AppBar(
          title: Text(_editing
              ? lang.t('লিংক কার্ড এডিট', 'Edit Link Card')
              : lang.t('নতুন লিংক কার্ড', 'New Link Card'))),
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
                                  Text(
                                      lang.t('কার্ডের ছবি বেছে নিন (ঐচ্ছিক)',
                                          'Pick a card image (optional)'),
                                      style: const TextStyle(
                                          color: AppColors.textMuted)),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
                if (previewBytes != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _imageData = null;
                        _imageTouched = true;
                      }),
                      icon: const Icon(Icons.close, size: 17),
                      label: Text(lang.t('ছবি সরান', 'Remove image')),
                    ),
                  ),
                const SizedBox(height: 16),
                // ------------------------------------------------ title
                TextFormField(
                  controller: _title,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: lang.t('শিরোনাম', 'Title'),
                    hintText: lang.t(
                        'যেমন: আজকের বিশেষ কাজ', 'e.g. Today\'s special work'),
                    prefixIcon: const Icon(Icons.title),
                    counterText: '',
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) {
                      return lang.t('শিরোনাম দিন', 'Please enter a title');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                // ------------------------------------------------- link
                TextFormField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: lang.t(
                        'লিংক (Start চাপলে খুলবে)', 'Link (opens on Start)'),
                    hintText: 'https://...',
                    prefixIcon: const Icon(Icons.link),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (!s.startsWith('http://') && !s.startsWith('https://')) {
                      return lang.t(
                          'লিংক http:// বা https:// দিয়ে শুরু হতে হবে',
                          'Link must start with http:// or https://');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                // ------------------------------------------- sort order
                TextFormField(
                  controller: _sortOrder,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: lang.t('ক্রম (ছোট সংখ্যা আগে দেখাবে)',
                        'Order (smaller number shows first)'),
                    prefixIcon: const Icon(Icons.sort),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return null;
                    if (int.tryParse(s) == null) {
                      return lang.t('সঠিক সংখ্যা দিন', 'Enter a valid number');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(lang.t('চালু রাখুন', 'Keep switched on')),
                  subtitle: Text(
                      lang.t('চালু থাকলে সবার ড্যাশবোর্ডে দেখা যাবে',
                          'When on, it shows on every dashboard'),
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12.5)),
                  value: _isActive,
                  onChanged: (v) => setState(() => _isActive = v),
                ),
                const SizedBox(height: 20),
                GradientButton(
                  label: _editing
                      ? lang.t('সংরক্ষণ করুন', 'Save')
                      : lang.t('কার্ড যোগ করুন', 'Add Card'),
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
