import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../live/call_screen.dart';
import '../live/live_api.dart';
import '../live/live_controller.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../widgets/common_widgets.dart';
import 'dm_api.dart';
import 'dm_chat_screen.dart';

/// Shared entry actions for direct messages and user-to-user calls,
/// used by the feed (Message button), the public profile page, the DM
/// list search and the DM chat header — one implementation of the
/// blocked/busy/error handling everywhere.

/// Get-or-create the conversation with [user] and open the chat.
/// Returns after the chat screen is popped (callers refresh badges).
/// A blocked pair (403) shows a friendly message and opens nothing.
Future<void> openDmChat(BuildContext context, DmUser user) async {
  final lang = context.read<LanguageController>();
  final myId = context.read<AuthProvider>().user?.id;
  if (user.id.isEmpty || user.id == myId) {
    showMessage(
      context,
      lang.t('নিজেকে মেসেজ করা যায় না।', 'You cannot message yourself.'),
      error: true,
    );
    return;
  }
  try {
    final conversation =
        await DmApi(context.read<ApiService>()).createConversation(user.id);
    if (!context.mounted) return;
    if (conversation.id.isEmpty) {
      showMessage(
        context,
        lang.t('চ্যাট খোলা যায়নি। আবার চেষ্টা করুন।',
            'Could not open the chat. Please try again.'),
        error: true,
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DmChatScreen(
          conversationId: conversation.id,
          other: conversation.other.id.isNotEmpty ? conversation.other : user,
          blockedByMe: conversation.blockedByMe,
          blockedMe: conversation.blockedMe,
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      showMessage(context, dmErrorMessage(e, lang), error: true);
    }
  }
}

/// Start a 1-1 audio/video call to any user (POST /live/call), connect
/// the shared live controller, then open the call screen in ringing
/// state — the same flow the admin call buttons use. Blocked (403),
/// busy and not-configured (503) all surface as friendly messages.
Future<void> startUserCall(
  BuildContext context, {
  required String userId,
  required String peerName,
  required bool video,
}) async {
  final lang = context.read<LanguageController>();
  final myId = context.read<AuthProvider>().user?.id;
  if (userId.isEmpty || userId == myId) {
    showMessage(
      context,
      lang.t('নিজেকে কল করা যায় না।', 'You cannot call yourself.'),
      error: true,
    );
    return;
  }
  final controller = LiveController.instance;
  if (controller.isActive) {
    showMessage(
      context,
      lang.t('আগে চলমান লাইভ সেশনটি শেষ করুন।',
          'End the current live session first.'),
      error: true,
    );
    return;
  }
  final api = LiveApi(context.read<ApiService>());
  String? createdCallId;
  try {
    final join = await api.callUser(userId, video: video);
    if (!join.hasGrant || join.id == null) {
      throw const ApiException('live grant missing', 503);
    }
    final callId = join.id!;
    createdCallId = callId;
    final result = await controller.connect(
      kind: LiveKind.call,
      url: join.url,
      token: join.token,
      sessionId: callId,
      peerName: peerName,
      video: video,
      publishMic: true,
      publishCamera: video,
      fgsTitle: lang.t('কল চলছে', 'Call active'),
      fgsBody: lang.t(
        '$peerName-এর সঙ্গে কল চলছে — শেষ করতে End চাপুন।',
        'Call with $peerName is on — tap End to finish.',
      ),
      fgsEndLabel: lang.t('শেষ করুন', 'End'),
      endAction: () => api.endCall(callId),
      reopenBuilder: (_) => CallScreen(
        callId: callId,
        peerName: peerName,
        video: video,
        isCaller: true,
      ),
    );
    if (!context.mounted) return;
    if (result.micPermissionDenied) {
      showMessage(
        context,
        lang.t(
          'মাইকের অনুমতি পাওয়া যায়নি — অপর পক্ষ আপনার কথা শুনতে পাবেন না।',
          'Microphone permission denied — the other side cannot hear you.',
        ),
      );
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CallScreen(
          callId: callId,
          peerName: peerName,
          video: video,
          isCaller: true,
        ),
      ),
    );
  } catch (e) {
    // Connect failed after creating the call: end it so the other side
    // is not left ringing for a call nobody is in.
    if (createdCallId != null && !controller.isActive) {
      try {
        await api.endCall(createdCallId);
      } catch (_) {
        // Best effort.
      }
    }
    if (context.mounted) {
      final message = (e is ApiException && e.statusCode == 403)
          ? lang.t(
              'এই ইউজারকে এখন কল করা যাচ্ছে না (ব্লক করা আছে)।',
              'You cannot call this user right now (blocked).',
            )
          : liveErrorMessage(e, lang);
      showMessage(context, message, error: true);
    }
  }
}
