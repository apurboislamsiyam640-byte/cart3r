import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/support_message.dart';
import '../theme/app_theme.dart';

/// Shared chat UI for the in-app support threads — used by the user's
/// Support screen and the admin's support inbox. [isOwn] decides which
/// side a bubble sits on (the user's own messages on the user screen,
/// the admin's replies on the admin screen).

String supportTimeLabel(DateTime? dt) {
  if (dt == null) return '';
  final local = dt.toLocal();
  final h = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final m = local.minute.toString().padLeft(2, '0');
  final ampm = local.hour < 12 ? 'AM' : 'PM';
  return '$h:$m $ampm';
}

class SupportMessageBubble extends StatelessWidget {
  final SupportMessage message;
  final bool own;

  /// Long-press delete (own messages on the user screen; any message on
  /// the admin screen). Null = no delete affordance. The callback does
  /// the API call; this widget shows the confirm dialog first.
  final Future<void> Function()? onDelete;

  /// DM threads: label the action/placeholder explicitly as
  /// delete-for-everyone (the soft delete hides it on BOTH sides).
  final bool deleteForEveryone;

  const SupportMessageBubble(
      {super.key,
      required this.message,
      required this.own,
      this.onDelete,
      this.deleteForEveryone = false});

  Future<void> _confirmDelete(
      BuildContext context, LanguageController? lang) async {
    String t(String bn, String en) => lang?.t(bn, en) ?? bn;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.navyCard,
        title: Text(deleteForEveryone
            ? t('সবার জন্য ডিলিট করবেন?', 'Delete for everyone?')
            : t('মেসেজ ডিলিট করবেন?', 'Delete this message?')),
        content: Text(t(
            'মেসেজটি দুই পক্ষের কাছেই "সবার জন্য ডিলিট করা হয়েছে" হিসেবে দেখাবে — কেউ আর আসল মেসেজটি দেখতে পাবেন না।',
            'Both sides will see "This message was deleted for everyone" — nobody can see the original anymore.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(t('না', 'No'))),
          ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(deleteForEveryone
                  ? t('সবার জন্য ডিলিট', 'Delete for everyone')
                  : t('ডিলিট করুন', 'Delete'))),
        ],
      ),
    );
    if (confirmed == true) await onDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    // Parent screens rebuild on language change, so reading the live
    // controller here keeps the placeholder/dialog language correct.
    final lang = LanguageController.instance;
    final deletedLabel = deleteForEveryone
        ? (lang?.t('মেসেজটি সবার জন্য ডিলিট করা হয়েছে',
                'This message was deleted for everyone') ??
            'মেসেজটি সবার জন্য ডিলিট করা হয়েছে')
        : (lang?.t('মেসেজটি ডিলিট করা হয়েছে', 'This message was deleted') ??
            'মেসেজটি ডিলিট করা হয়েছে');
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: (onDelete == null || message.isDeleted)
            ? null
            : () => _confirmDelete(context, lang),
        child: Container(
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            gradient:
                (own && !message.isDeleted) ? AppColors.primaryGradient : null,
            color: (own && !message.isDeleted)
                ? null
                : Colors.white.withOpacity(0.07),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(own ? 16 : 4),
              bottomRight: Radius.circular(own ? 4 : 16),
            ),
            border: (own && !message.isDeleted)
                ? null
                : Border.all(color: Colors.white.withOpacity(0.12)),
          ),
          child: Column(
            crossAxisAlignment:
                own ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (message.isDeleted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.block_outlined,
                        size: 15, color: AppColors.textMuted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(deletedLabel,
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontStyle: FontStyle.italic,
                              color: AppColors.textMuted)),
                    ),
                  ],
                ),
              if (!message.isDeleted && message.imageBytes != null) ...[
                GestureDetector(
                  onTap: () => _openImageViewer(context, message.imageBytes!),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      message.imageBytes!,
                      width: 220,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (!message.isDeleted && message.message.isNotEmpty)
                Text(message.message,
                    style: const TextStyle(fontSize: 14.5, height: 1.35)),
              const SizedBox(height: 4),
              Text(
                supportTimeLabel(message.createdAt),
                style: TextStyle(
                  fontSize: 10.5,
                  color: (own && !message.isDeleted)
                      ? Colors.white.withOpacity(0.75)
                      : AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen photo viewer (tap a chat photo): pinch-zoom, tap ✕ or
/// back to return to the thread.
void _openImageViewer(BuildContext context, Uint8List bytes) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (ctx) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4,
          child: Image.memory(bytes, fit: BoxFit.contain),
        ),
      ),
    ),
  ));
}

/// Bottom message input: photo button + text field + gradient send
/// button. When a photo is picked, [pendingImageData] (base64 JPEG)
/// shows as a preview strip above the input with a remove button; the
/// photo can be sent with or without caption text.
class SupportComposer extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  final bool sending;
  final String hint;

  /// Opens the gallery picker (null hides the photo button).
  final VoidCallback? onPickImage;
  final bool pickingImage;

  /// Base64 JPEG waiting to be sent, shown as a preview strip.
  final String? pendingImageData;
  final VoidCallback? onRemoveImage;

  const SupportComposer({
    super.key,
    required this.controller,
    required this.onSend,
    required this.hint,
    this.sending = false,
    this.onPickImage,
    this.pickingImage = false,
    this.pendingImageData,
    this.onRemoveImage,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.navyCard.withOpacity(0.85),
        border: Border(top: BorderSide(color: Colors.white.withOpacity(0.08))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pendingImageData != null) ...[
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    base64Decode(pendingImageData!),
                    width: 84,
                    height: 84,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  top: -8,
                  right: -8,
                  child: GestureDetector(
                    onTap: onRemoveImage,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: AppColors.danger,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close,
                          size: 15, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (onPickImage != null) ...[
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.07),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.14)),
                  ),
                  child: IconButton(
                    onPressed: pickingImage ? null : onPickImage,
                    icon: pickingImage
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          )
                        : Icon(Icons.photo_outlined,
                            color: AppColors.electricBlue, size: 21),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: hint,
                    counterText: '',
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.06),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide:
                          BorderSide(color: Colors.white.withOpacity(0.14)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide:
                          BorderSide(color: Colors.white.withOpacity(0.14)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: AppColors.electricBlue),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white),
                        )
                      : const Icon(Icons.send, color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
