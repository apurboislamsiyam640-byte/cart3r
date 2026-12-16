import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'call_screen.dart';
import 'live_api.dart';
import 'live_controller.dart';
import 'ringtone.dart';

/// Incoming 1-1 call (from the admin or any other user). Pushed by
/// the shell poller (once
/// per call id) and reachable from a push tap via the same poller.
/// Polls while ringing so a cancelled call dismisses itself.
class IncomingCallScreen extends StatefulWidget {
  final IncomingCall call;
  const IncomingCallScreen({super.key, required this.call});

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with SingleTickerProviderStateMixin {
  Timer? _poll;
  Timer? _timeout;
  bool _busy = false;
  bool _done = false;
  late final AnimationController _pulse;

  LiveApi get _api => LiveApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1400))
      ..repeat(reverse: true);
    // Real ringtone loop + haptic pulses while ringing.
    CallTones.instance.startRingtone();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check());
    // Nobody rings forever: after 60s the call is treated as missed
    // locally too (the server marks it missed on its own schedule).
    _timeout = Timer(const Duration(seconds: 60), () {
      if (!mounted || _busy || _done) return;
      _done = true;
      CallTones.instance.stop();
      final lang = context.read<LanguageController>();
      showMessage(
          context, lang.t('কলটি আর নেই।', 'The call is no longer ringing.'));
      Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _timeout?.cancel();
    _pulse.dispose();
    // Covers every exit path (accept, decline, timeout, back, gone).
    CallTones.instance.stop();
    super.dispose();
  }

  Future<void> _check() async {
    if (_busy || _done) return;
    try {
      final status = await _api.status();
      if (!mounted || _busy || _done) return;
      final incoming = status.incomingCall;
      if (incoming == null || incoming.id != widget.call.id) {
        _done = true;
        CallTones.instance.stop();
        final lang = context.read<LanguageController>();
        showMessage(
            context, lang.t('কলটি আর নেই।', 'The call is no longer ringing.'));
        Navigator.of(context).maybePop();
      }
    } catch (_) {
      // Keep ringing; accept/decline surface their own errors.
    }
  }

  Future<void> _accept() async {
    if (_busy) return;
    final lang = context.read<LanguageController>();
    final controller = LiveController.instance;
    if (controller.isActive) {
      showMessage(
        context,
        lang.t(
          'আগে চলমান লাইভ সেশনটি শেষ করুন, তারপর কল ধরুন।',
          'End the current live session first, then answer the call.',
        ),
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    // Stop ringing the moment the user answers.
    CallTones.instance.stop();
    var accepted = false;
    try {
      final join = await _api.acceptCall(widget.call.id);
      accepted = true;
      if (!join.hasGrant) {
        throw const ApiException('live grant missing', 503);
      }
      final result = await controller.connect(
        kind: LiveKind.call,
        url: join.url,
        token: join.token,
        sessionId: widget.call.id,
        peerName: widget.call.callerName,
        video: widget.call.video,
        publishMic: true,
        publishCamera: widget.call.video,
        fgsTitle: lang.t('কল চলছে', 'Call active'),
        fgsBody: lang.t(
          '${widget.call.callerName}-এর সঙ্গে কল চলছে — শেষ করতে End চাপুন।',
          'Call with ${widget.call.callerName} is on — tap End to finish.',
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        endAction: () => _api.endCall(widget.call.id),
        reopenBuilder: (_) => CallScreen(
          callId: widget.call.id,
          peerName: widget.call.callerName,
          video: widget.call.video,
          isCaller: false,
        ),
      );
      _done = true;
      if (!mounted) return;
      if (result.micPermissionDenied) {
        showMessage(
          context,
          lang.t(
            'মাইকের অনুমতি পাওয়া যায়নি — অপর পক্ষ আপনার কথা শুনতে পাবেন না।',
            'Microphone permission denied — the other side cannot hear you.',
          ),
        );
      }
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => CallScreen(
            callId: widget.call.id,
            peerName: widget.call.callerName,
            video: widget.call.video,
            isCaller: false,
          ),
        ),
      );
    } catch (e) {
      // Accept/connect failed: end the call server-side so the caller is
      // not left ringing.
      if (accepted && !controller.isActive) {
        try {
          await _api.endCall(widget.call.id);
        } catch (_) {
          // Best effort.
        }
      }
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, liveErrorMessage(e, lang), error: true);
        // Still on the ringing screen: ring again.
        if (!_done) CallTones.instance.startRingtone();
      }
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    _done = true;
    CallTones.instance.stop();
    try {
      await _api.declineCall(widget.call.id);
    } catch (_) {
      // Declining locally still dismisses; server marks it missed.
    }
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final name = widget.call.callerName;
    return GradientScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              FadeSlideIn(
                child: Column(
                  children: [
                    AnimatedBuilder(
                      animation: _pulse,
                      builder: (context, child) {
                        final t = Curves.easeInOut.transform(_pulse.value);
                        return Container(
                          width: 112 + 26 * t,
                          height: 112 + 26 * t,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: AppColors.purpleBright
                                    .withOpacity(0.55 * (1 - t)),
                                width: 2.5),
                          ),
                          alignment: Alignment.center,
                          child: child,
                        );
                      },
                      child: Container(
                        width: 112,
                        height: 112,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppColors.primaryGradient,
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.purple.withOpacity(0.55),
                              blurRadius: 30,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          name.trim().isEmpty
                              ? 'A'
                              : name.trim()[0].toUpperCase(),
                          style: const TextStyle(
                              fontSize: 46, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      name,
                      style: const TextStyle(
                          fontSize: 23, fontWeight: FontWeight.w900),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.call.video
                          ? lang.t('ভিডিও কল করছেন…', 'is video calling…')
                          : lang.t('অডিও কল করছেন…', 'is calling…'),
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 15),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _roundButton(
                    icon: Icons.call_end,
                    label: lang.t('নেব না', 'Decline'),
                    color: AppColors.danger,
                    onTap: _busy ? null : _decline,
                  ),
                  _roundButton(
                    icon: widget.call.video ? Icons.videocam : Icons.call,
                    label: lang.t('ধরুন', 'Accept'),
                    color: AppColors.green,
                    onTap: _busy ? null : _accept,
                  ),
                ],
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roundButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withOpacity(onTap == null ? 0.45 : 0.92),
              boxShadow: [
                BoxShadow(
                    color: color.withOpacity(0.5),
                    blurRadius: 18,
                    offset: const Offset(0, 6)),
              ],
            ),
            child: _busy && color == AppColors.green
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(
                        strokeWidth: 2.6, color: Colors.white),
                  )
                : Icon(icon, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 8),
        Text(label,
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: AppColors.textMuted)),
      ],
    );
  }
}
