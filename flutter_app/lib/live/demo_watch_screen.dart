import 'dart:async';

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'live_api.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// Live Demo: admin shares screen + voice, everyone else watches and
/// listens (subscribe-only token — viewers cannot publish).
///
/// User mode joins on open. Admin mode expects the controller to be
/// connected already (Admin Live screen starts/joins the demo, then
/// pushes this); controls are mic, screen on/off, Leave (demo keeps
/// running, rejoin from Admin Live) and End demo (for everyone).
class DemoWatchScreen extends StatefulWidget {
  final bool admin;
  const DemoWatchScreen({super.key, this.admin = false});

  @override
  State<DemoWatchScreen> createState() => _DemoWatchScreenState();
}

class _DemoWatchScreenState extends State<DemoWatchScreen> {
  bool _joining = false;
  bool _leaving = false;
  String? _error;
  Timer? _poll;

  LiveController get _controller => LiveController.instance;
  LiveKind get _kind => widget.admin ? LiveKind.demoAdmin : LiveKind.demoWatch;
  bool get _inDemo => _controller.isActive && _controller.kind == _kind;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onController);
    if (!_inDemo && !widget.admin) {
      _join();
    }
    // If the demo ends while watching, the room disconnect normally
    // tells us; this poll is the safety net.
    if (!widget.admin) {
      _poll =
          Timer.periodic(const Duration(seconds: 6), (_) => _checkStillLive());
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (!_inDemo && !_leaving && !_joining && _error == null) {
      _leaving = true;
      final lang = context.read<LanguageController>();
      showMessage(
          context, lang.t('Live Demo শেষ হয়েছে।', 'The Live Demo has ended.'));
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  Future<void> _checkStillLive() async {
    if (!_inDemo || _leaving) return;
    try {
      final status = await LiveApi(context.read<ApiService>()).status();
      if (!status.demoActive && mounted && _inDemo) {
        _leaving = true;
        await _controller.endLocal();
        if (mounted) {
          final lang = context.read<LanguageController>();
          showMessage(context,
              lang.t('Live Demo শেষ হয়েছে।', 'The Live Demo has ended.'));
          Navigator.of(context).maybePop();
        }
      }
    } catch (_) {
      // Poll is a safety net only; room events are the main signal.
    }
  }

  Future<void> _join() async {
    if (_joining) return;
    final lang = context.read<LanguageController>();
    final api = LiveApi(context.read<ApiService>());
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final join = await api.demo();
      if (!join.active || !join.hasGrant) {
        if (mounted) {
          setState(() => _error = lang.t(
                'এখন কোনো Live Demo চলছে না। Admin শুরু করলে এখানে দেখা যাবে।',
                'No Live Demo is running right now. It will appear here when admin starts one.',
              ));
        }
        return;
      }
      await _controller.connect(
        kind: LiveKind.demoWatch,
        url: join.url,
        token: join.token,
        sessionId: join.id,
        reopenBuilder: (_) => const DemoWatchScreen(),
      );
    } on LiveBusyException {
      if (mounted) {
        setState(() => _error = lang.t(
              'আগে চলমান লাইভ সেশনটি শেষ করুন, তারপর Demo দেখুন।',
              'End the current live session first, then watch the Demo.',
            ));
      }
    } catch (e) {
      if (mounted) setState(() => _error = liveErrorMessage(e, lang));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _leave() async {
    _leaving = true;
    await _controller.endLocal();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _endDemo() async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'Live Demo শেষ করবেন?',
      titleEn: 'End the Live Demo?',
      bodyBn: 'সবার দেখা বন্ধ হয়ে যাবে। শুধু নিজে বের হতে চাইলে Leave চাপুন।',
      bodyEn:
          'Watching will stop for everyone. Use Leave to only step out yourself.',
    );
    if (!ok || !mounted) return;
    _leaving = true;
    await _controller.requestEnd();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final track = widget.admin
        ? _controller.localVideoTrack(lk.TrackSource.screenShareVideo)
        : _controller.remoteVideoTrack(preferScreen: true);
    final adminSpeaking =
        _controller.remoteParticipants.any((p) => _controller.isSpeaking(p));
    final viewers = _controller.remoteParticipants.length;

    return GradientScaffold(
      appBar: AppBar(
        title: const Text('Live Demo'),
        actions: [
          if (_inDemo)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: StatusPill(
                  label: widget.admin
                      ? lang.t('$viewers জন দেখছেন', '$viewers watching')
                      : 'LIVE',
                  color: AppColors.green,
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const ReconnectBanner(),
            Expanded(
              child: _joining
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(lang.t('Live Demo-তে যুক্ত হচ্ছেন…',
                              'Joining the Live Demo…')),
                        ],
                      ),
                    )
                  : _error != null
                      ? EmptyState(
                          icon: Icons.live_tv_outlined,
                          message: _error!,
                          onRetry: _join,
                        )
                      : !_inDemo
                          ? EmptyState(
                              icon: Icons.live_tv_outlined,
                              message: lang.t(
                                'Demo-তে যুক্ত নেই। Admin Live থেকে শুরু বা আবার যুক্ত হোন।',
                                'Not connected to the demo. Start or rejoin from Admin Live.',
                              ),
                            )
                          : LiveVideoSurface(
                              track: track,
                              waitingBn: widget.admin
                                  ? 'আপনার স্ক্রিন শেয়ার বন্ধ আছে। নিচের বাটনে চালু করুন।'
                                  : 'Admin-এর স্ক্রিন আসছে…',
                              waitingEn: widget.admin
                                  ? 'Your screen share is off. Turn it on below.'
                                  : "Admin's screen is on its way…",
                            ),
            ),
            if (_inDemo) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  children: [
                    SpeakingName(
                      name: widget.admin
                          ? lang.t('আপনি (Admin)', 'You (Admin)')
                          : 'Admin',
                      speaking:
                          widget.admin ? _controller.micOn : adminSpeaking,
                      muted: widget.admin && !_controller.micOn,
                    ),
                    const Spacer(),
                    if (!widget.admin)
                      Text(
                        lang.t(
                            'শুধু দেখা ও শোনা যাবে', 'Watch and listen only'),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (widget.admin) ...[
                      LiveControlButton(
                        icon: _controller.micOn ? Icons.mic : Icons.mic_off,
                        label: lang.t('মাইক', 'Mic'),
                        active: _controller.micOn,
                        onTap: () => _controller.toggleMic(),
                      ),
                      LiveControlButton(
                        icon: _controller.screenOn
                            ? Icons.screen_share
                            : Icons.stop_screen_share,
                        label: lang.t('স্ক্রিন', 'Screen'),
                        active: _controller.screenOn,
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final ok = await _controller.toggleScreen();
                          if (!ok) {
                            messenger.showSnackBar(liveSnackBar(
                              lang.t('স্ক্রিন শেয়ারের অনুমতি দেওয়া হয়নি।',
                                  'Screen-share permission was not given.'),
                              error: true,
                            ));
                          }
                        },
                      ),
                    ],
                    LiveControlButton(
                      icon: Icons.logout,
                      label: lang.t('Leave', 'Leave'),
                      onTap: _leave,
                    ),
                    if (widget.admin)
                      LiveControlButton(
                        icon: Icons.call_end,
                        label: lang.t('Demo শেষ', 'End demo'),
                        danger: true,
                        onTap: _endDemo,
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
