import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/support_message.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/image_picker_helper.dart';
import '../widgets/support_chat.dart';

/// In-app support chat with the admin. The user writes here, the admin
/// replies from the Admin Panel, and replies also arrive as in-app
/// notifications. WhatsApp stays available as a second channel — the
/// green card at the top opens it, using the server's `support_whatsapp`
/// setting (owner's number as fallback), exactly like Settings.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const String _fallbackWhatsapp = '+8801943857640';

  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<SupportMessage> _messages = const [];
  bool _loading = true;
  bool _sending = false;
  bool _picking = false;
  String? _pendingImage;
  String? _error;
  String _supportWhatsapp = _fallbackWhatsapp;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _loadWhatsapp();
    // Admin replies appear on their own while this screen is open —
    // no manual refresh needed (owner's request).
    _refreshTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadWhatsapp() async {
    try {
      final settings = await context.read<ApiService>().settings();
      if (mounted && settings.supportWhatsapp.trim().isNotEmpty) {
        setState(() => _supportWhatsapp = settings.supportWhatsapp.trim());
      }
    } catch (_) {
      // Offline: fallback number stays.
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final thread = await context.read<ApiService>().supportThread();
      if (mounted) {
        final changed = thread.length != _messages.length;
        setState(() {
          _messages = thread;
          _loading = false;
          _error = null;
        });
        if (!silent || changed) _scrollToBottom();
      }
    } on ApiException catch (e) {
      if (mounted && !silent) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _deleteMessage(SupportMessage m) async {
    try {
      await context.read<ApiService>().deleteSupportMessage(m.id);
      if (mounted) {
        setState(() {
          _messages = [
            for (final x in _messages)
              if (x.id == m.id)
                SupportMessage(
                    id: x.id,
                    sender: x.sender,
                    message: '',
                    isDeleted: true,
                    createdAt: x.createdAt)
              else
                x,
          ];
        });
      }
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _pickImage() async {
    setState(() => _picking = true);
    try {
      final data = await ImagePickerHelper.pickJpegBase64();
      if (data != null && mounted) setState(() => _pendingImage = data);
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

  Future<void> _send() async {
    final text = _input.text.trim();
    if ((text.isEmpty && _pendingImage == null) || _sending) return;
    setState(() => _sending = true);
    try {
      final saved = await context
          .read<ApiService>()
          .sendSupportMessage(text, imageData: _pendingImage);
      if (mounted) {
        setState(() {
          if (saved != null) {
            _messages = [..._messages, saved];
          }
          _input.clear();
          _pendingImage = null;
          _sending = false;
        });
        if (saved == null) {
          // Server did not echo the message back — refetch the thread.
          await _load();
        } else {
          _scrollToBottom();
        }
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showMessage(context, e.message, error: true);
      }
    }
  }

  String get _whatsappDigits {
    var digits = _supportWhatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('01')) digits = '880$digits';
    return digits;
  }

  Future<void> _openWhatsapp() async {
    final lang = context.read<LanguageController>();
    final uri = Uri.parse('https://wa.me/$_whatsappDigits');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      showMessage(
          context,
          lang.t('WhatsApp খোলা যায়নি। নম্বরটি হলো $_supportWhatsapp',
              'Could not open WhatsApp. The number is $_supportWhatsapp'),
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(
        title: Text(lang.t('সাপোর্ট', 'Support')),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: lang.t('রিফ্রেশ', 'Refresh'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: InkWell(
                onTap: _openWhatsapp,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    color: AppColors.green.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                    border:
                        Border.all(color: AppColors.green.withOpacity(0.45)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.chat, color: AppColors.green, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                lang.t('WhatsApp-এও যোগাযোগ করতে পারেন',
                                    'You can also reach us on WhatsApp'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13.5)),
                            Text(_supportWhatsapp,
                                style: const TextStyle(
                                    color: AppColors.textMuted, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      const Icon(Icons.open_in_new,
                          color: AppColors.green, size: 17),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          onRetry: _load,
                        )
                      : _messages.isEmpty
                          ? EmptyState(
                              icon: Icons.support_agent_outlined,
                              message: lang.t(
                                  'কোনো সমস্যা বা প্রশ্ন থাকলে এখানে লিখুন। Admin উত্তর দিলে নোটিফিকেশনে জানতে পারবেন।',
                                  'Write your problem or question here. You will get a notification when the admin replies.'),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                controller: _scroll,
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.all(16),
                                itemCount: _messages.length,
                                itemBuilder: (context, i) {
                                  final m = _messages[i];
                                  return SupportMessageBubble(
                                    message: m,
                                    own: m.isFromUser,
                                    onDelete: m.isFromUser
                                        ? () => _deleteMessage(m)
                                        : null,
                                  );
                                },
                              ),
                            ),
            ),
            SupportComposer(
              controller: _input,
              sending: _sending,
              onSend: _send,
              hint: lang.t('আপনার বার্তা লিখুন…', 'Type your message…'),
              onPickImage: _pickImage,
              pickingImage: _picking,
              pendingImageData: _pendingImage,
              onRemoveImage: () => setState(() => _pendingImage = null),
            ),
          ],
        ),
      ),
    );
  }
}
