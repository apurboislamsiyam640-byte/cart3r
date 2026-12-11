import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'live_api.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// 1-1 audio/video call with the admin (either side).
///
/// The caller (admin) connects before pushing this screen and polls the
/// call state while ringing, so declined/missed/ended shows plainly
/// instead of ringing forever. The callee arrives here after Accept.
/// Both sides poll while in the call as a safety net for the other
/// side ending it; room disconnect is the main signal.
class CallScreen extends StatefulWidget {
  final String callId;
  final String peerName;
  final bool video;
  final bool isCaller;

  const CallScreen({
    super.key,
    required this.callId,
    required this.peerName,
    required this.video,
    required this.isCaller,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  Timer? _poll;
  bool _leaving = false;
  String? _statusText;

  LiveController get _controller => LiveController.instance;
  bool get _inCall =>
      _controller.isActive &&
      _controller.kind == LiveKind.call &&
      _controller.sessionId == widget.callId;
  LiveApi get _api => LiveApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onController);
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollCall());
    _pollCall();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (!_inCall && !_leaving) {
      _finish(langEnded());
      return;
    }
    setState(() {});
  }

  String langEnded() {
    final lang = context.read<LanguageController>();
    return lang.t('কল শেষ হয়েছে।', 'The call has ended.');
  }

  Future<void> _pollCall() async {
    if (_leaving) return;
    try {
      final info = await _api.call(widget.callId);
      if (!mounted || _leaving) return;
      final lang = context.read<LanguageController>();
      if (info.isEnded) {
        final message = switch (info.status) {
          'declined' => lang.t('${widget.peerName} কলটি নেননি।',
              '${widget.peerName} declined the call.'),
          'missed' => lang.t('${widget.peerName} কলটি ধরেননি।',
              '${widget.peerName} did not answer.'),
          _ => langEnded(),
        };
        _leaving = true;
        await _controller.endLocal();
        if (mounted) {
          showMessage(context, message);
          Navigator.of(context).maybePop();
        }
        return;
      }
      setState(() {
        _statusText = _controller.hasRemote
            ? null
            : info.isRinging
                ? lang.t('রিং হচ্ছে…', 'Ringing…')
                : lang.t('সংযোগ হচ্ছে…', 'Connecting…');
      });
    } catch (_) {
      // Poll is a safety net; room events are the main signal.
    }
  }

  void _finish(String message) {
    if (_leaving || !mounted) return;
    _leaving = true;
    showMessage(context, message);
    Navigator.of(context).maybePop();
  }

  Future<void> _end() async {
    _leaving = true;
    await _controller.requestEnd();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final remoteTrack = _controller.remoteVideoTrack(preferScreen: false);
    final localTrack = _controller.localVideoTrack();
    final peerSpeaking =
        _controller.remoteParticipants.any((p) => _controller.isSpeaking(p));

    return GradientScaffold(
      appBar: AppBar(
        title: Text(widget.video
            ? lang.t('ভিডিও কল', 'Video call')
            : lang.t('অডিও কল', 'Audio call')),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const ReconnectBanner(),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: widget.video && remoteTrack != null
                        ? LiveVideoSurface(
                            track: remoteTrack,
                            waitingBn: '',
                            waitingEn: '',
                            contain: false,
                          )
                        : _audioPlaceholder(lang, peerSpeaking),
                  ),
                  if (widget.video && localTrack != null)
                    Positioned(
                      right: 14,
                      top: 14,
                      width: 104,
                      height: 140,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: LiveVideoSurface(
                          track: localTrack,
                          waitingBn: '',
                          waitingEn: '',
                          contain: false,
                        ),
                      ),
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
                    label: lang.t('মাইক', 'Mic'),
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
                  if (widget.video) ...[
                    LiveControlButton(
                      icon: _controller.cameraOn
                          ? Icons.videocam
                          : Icons.videocam_off,
                      label: lang.t('ক্যামেরা', 'Camera'),
                      active: _controller.cameraOn,
                      onTap: () => _controller.toggleCamera(),
                    ),
                    LiveControlButton(
                      icon: Icons.cameraswitch_outlined,
                      label: lang.t('ক্যামেরা বদল', 'Flip'),
                      onTap: _controller.cameraOn
                          ? () => _controller.flipCamera()
                          : null,
                    ),
                  ],
                  LiveControlButton(
                    icon: _controller.speakerOn
                        ? Icons.volume_up
                        : Icons.volume_down,
                    label: lang.t('স্পিকার', 'Speaker'),
                    active: _controller.speakerOn,
                    onTap: () => _controller.toggleSpeaker(),
                  ),
                  LiveControlButton(
                    icon: Icons.call_end,
                    label: lang.t('শেষ করুন', 'End'),
                    danger: true,
                    onTap: _end,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _audioPlaceholder(LanguageController lang, bool peerSpeaking) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.primaryGradient,
              boxShadow: peerSpeaking
                  ? [
                      BoxShadow(
                        color: AppColors.green.withOpacity(0.65),
                        blurRadius: 26,
                        spreadRadius: 3,
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              widget.peerName.trim().isEmpty
                  ? '?'
                  : widget.peerName.trim()[0].toUpperCase(),
              style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            widget.peerName,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            _statusText ??
                (_controller.hasRemote
                    ? lang.t('কল চলছে', 'In call')
                    : lang.t('সংযোগ হচ্ছে…', 'Connecting…')),
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
