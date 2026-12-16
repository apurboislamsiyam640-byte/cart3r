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
import 'ringtone.dart';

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
  Timer? _ticker;
  bool _leaving = false;
  String? _statusText;

  /// When the call connected (remote joined / server answeredAt).
  /// Drives the mm:ss duration timer; null while still ringing.
  DateTime? _connectedAt;
  bool _ringbackOn = false;

  String get _durationLabel {
    final at = _connectedAt;
    if (at == null) return '';
    final secs = DateTime.now().difference(at).inSeconds;
    final h = secs ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final sec = (secs % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
  }

  void _markConnected(DateTime? answeredAt) {
    if (_connectedAt != null) return;
    _connectedAt = answeredAt ?? DateTime.now();
    _stopRingback();
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _startRingback() {
    if (_ringbackOn || _connectedAt != null || !widget.isCaller) return;
    _ringbackOn = true;
    CallTones.instance.startRingback();
  }

  void _stopRingback() {
    if (!_ringbackOn) return;
    _ringbackOn = false;
    CallTones.instance.stop();
  }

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
    if (_controller.hasRemote) {
      _markConnected(null);
    } else {
      // Caller hears a ring-back tone while the other side rings.
      _startRingback();
    }
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _pollCall());
    _pollCall();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _ticker?.cancel();
    _stopRingback();
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (_inCall && _controller.hasRemote) _markConnected(null);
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
      if (info.answeredAt != null) _markConnected(info.answeredAt);
      if (info.isEnded) {
        _stopRingback();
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
    _stopRingback();
    showMessage(context, message);
    Navigator.of(context).maybePop();
  }

  Future<void> _end() async {
    _leaving = true;
    _stopRingback();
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
                  // Peer name + status / duration, floating on video.
                  if (widget.video && remoteTrack != null)
                    Positioned(
                      left: 14,
                      top: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 9),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(999),
                          border:
                              Border.all(color: Colors.white.withOpacity(0.18)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _connectedAt != null
                                    ? AppColors.green
                                    : AppColors.orange,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(widget.peerName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(width: 8),
                            Text(
                              _connectedAt != null
                                  ? _durationLabel
                                  : (_statusText ??
                                      lang.t('সংযোগ হচ্ছে…', 'Connecting…')),
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()]),
                            ),
                          ],
                        ),
                      ),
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.navyCard.withOpacity(0.82),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.4),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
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
            width: 118,
            height: 118,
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
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.07),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.14)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _connectedAt != null
                        ? AppColors.green
                        : AppColors.orange,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _connectedAt != null
                      ? _durationLabel
                      : (_statusText ??
                          (_controller.hasRemote
                              ? lang.t('কল চলছে', 'In call')
                              : lang.t('সংযোগ হচ্ছে…', 'Connecting…'))),
                  style: const TextStyle(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
