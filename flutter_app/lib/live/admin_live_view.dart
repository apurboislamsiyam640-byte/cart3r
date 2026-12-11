import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// Admin watching one user's shared screen (live support). Voice both
/// ways. "Leave" disconnects only this phone — the user's session stays
/// open and can be rejoined from the Live list. "End session" ends it
/// for the user too (server call via the controller's end action).
class AdminLiveViewScreen extends StatefulWidget {
  final String sessionId;
  final String userName;

  const AdminLiveViewScreen({
    super.key,
    required this.sessionId,
    required this.userName,
  });

  @override
  State<AdminLiveViewScreen> createState() => _AdminLiveViewScreenState();
}

class _AdminLiveViewScreenState extends State<AdminLiveViewScreen> {
  bool _leaving = false;

  LiveController get _controller => LiveController.instance;
  bool get _inSession =>
      _controller.isActive &&
      _controller.kind == LiveKind.supportAdmin &&
      _controller.sessionId == widget.sessionId;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onController);
  }

  @override
  void dispose() {
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (!_inSession && !_leaving) {
      // User ended it / server cut it.
      _leaving = true;
      final lang = context.read<LanguageController>();
      showMessage(
        context,
        lang.t('সেশন শেষ হয়েছে।', 'The session has ended.'),
      );
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  Future<void> _leave() async {
    _leaving = true;
    await _controller.endLocal();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _endSession() async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'সেশন শেষ করবেন?',
      titleEn: 'End the session?',
      bodyBn:
          '${widget.userName}-এর স্ক্রিন শেয়ার বন্ধ হয়ে যাবে। শুধু নিজে বের হতে চাইলে Leave চাপুন — পরে আবার যুক্ত হওয়া যাবে।',
      bodyEn:
          "${widget.userName}'s screen share will stop. Use Leave if you only want to step out — you can rejoin later.",
    );
    if (!ok || !mounted) return;
    _leaving = true;
    await _controller.requestEnd();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final track = _controller.remoteVideoTrack(preferScreen: true);
    final userSpeaking =
        _controller.remoteParticipants.any((p) => _controller.isSpeaking(p));
    return GradientScaffold(
      appBar: AppBar(
        title: Text(widget.userName.isEmpty
            ? 'Live Support'
            : '${widget.userName} — Live Support'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const ReconnectBanner(),
            Expanded(
              child: LiveVideoSurface(
                track: track,
                waitingBn:
                    'ইউজারের স্ক্রিন আসছে… স্ক্রিন না এলে ইউজারকে অ্যাপে ফিরে আসতে বলুন।',
                waitingEn:
                    "Waiting for the user's screen… If it does not appear, ask the user to come back to the app.",
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  SpeakingName(
                    name: widget.userName.isEmpty
                        ? lang.t('ইউজার', 'User')
                        : widget.userName,
                    speaking: userSpeaking,
                  ),
                  const Spacer(),
                  StatusPill(
                    label: _controller.hasRemote
                        ? lang.t('যুক্ত আছেন', 'Connected')
                        : lang.t('অপেক্ষা…', 'Waiting…'),
                    color: _controller.hasRemote
                        ? AppColors.green
                        : AppColors.orange,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  LiveControlButton(
                    icon: _controller.micOn ? Icons.mic : Icons.mic_off,
                    label: lang.t('আমার মাইক', 'My mic'),
                    active: _controller.micOn,
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await _controller.toggleMic();
                      if (!ok) {
                        messenger.showSnackBar(liveSnackBar(
                          lang.t('মাইকের অনুমতি পাওয়া যায়নি।',
                              'Microphone permission denied.'),
                          error: true,
                        ));
                      }
                    },
                  ),
                  LiveControlButton(
                    icon: Icons.logout,
                    label: lang.t('Leave', 'Leave'),
                    onTap: _leave,
                  ),
                  LiveControlButton(
                    icon: Icons.call_end,
                    label: lang.t('সেশন শেষ', 'End session'),
                    danger: true,
                    onTap: _endSession,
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
