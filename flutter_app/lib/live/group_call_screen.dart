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

/// Group Call.
///
/// User: watches/listens to admin; mic stays locked until admin allows
/// speaking, then it turns on automatically (controller handles the
/// permission event) and a mute toggle appears.
/// Admin: camera + mic (screen share optional), participant list with
/// per-user speak toggles and allow-all / mute-all, Leave (call keeps
/// running) and End call (for everyone).
class GroupCallScreen extends StatefulWidget {
  final bool admin;
  const GroupCallScreen({super.key, this.admin = false});

  @override
  State<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends State<GroupCallScreen> {
  bool _joining = false;
  bool _leaving = false;
  String? _error;
  Timer? _poll;
  List<GroupParticipant> _participants = const [];
  bool _speakBusy = false;

  LiveController get _controller => LiveController.instance;
  LiveKind get _kind => widget.admin ? LiveKind.groupAdmin : LiveKind.groupUser;
  bool get _inGroup => _controller.isActive && _controller.kind == _kind;
  LiveApi get _api => LiveApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onController);
    if (!_inGroup && !widget.admin) _join();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (widget.admin) {
        _loadParticipants();
      } else {
        _checkStillLive();
      }
    });
    if (widget.admin) _loadParticipants();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (!_inGroup && !_leaving && !_joining && _error == null) {
      _leaving = true;
      final lang = context.read<LanguageController>();
      showMessage(context,
          lang.t('Group Call শেষ হয়েছে।', 'The Group Call has ended.'));
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {});
  }

  Future<void> _checkStillLive() async {
    if (!_inGroup || _leaving) return;
    try {
      final status = await _api.status();
      if (!status.groupActive && mounted && _inGroup) {
        _leaving = true;
        await _controller.endLocal();
        if (mounted) {
          final lang = context.read<LanguageController>();
          showMessage(context,
              lang.t('Group Call শেষ হয়েছে।', 'The Group Call has ended.'));
          Navigator.of(context).maybePop();
        }
      }
    } catch (_) {
      // Safety net only.
    }
  }

  Future<void> _join() async {
    if (_joining) return;
    final lang = context.read<LanguageController>();
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final join = await _api.group();
      if (!join.active || !join.hasGrant) {
        if (mounted) {
          setState(() => _error = lang.t(
                'এখন কোনো Group Call চলছে না। Admin শুরু করলে এখানে দেখা যাবে।',
                'No Group Call is running right now. It will appear here when admin starts one.',
              ));
        }
        return;
      }
      await _controller.connect(
        kind: LiveKind.groupUser,
        url: join.url,
        token: join.token,
        sessionId: join.id,
        fgsTitle: lang.t('Group Call চলছে', 'Group Call active'),
        fgsBody: lang.t(
          'আপনার মাইক চালু আছে — শেষ করতে End চাপুন।',
          'Your mic is on — tap End to finish.',
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        reopenBuilder: (_) => const GroupCallScreen(),
      );
    } on LiveBusyException {
      if (mounted) {
        setState(() => _error = lang.t(
              'আগে চলমান লাইভ সেশনটি শেষ করুন, তারপর Group Call-এ যুক্ত হোন।',
              'End the current live session first, then join the Group Call.',
            ));
      }
    } catch (e) {
      if (mounted) setState(() => _error = liveErrorMessage(e, lang));
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  Future<void> _loadParticipants() async {
    try {
      final list = await _api.adminGroupParticipants();
      if (mounted) setState(() => _participants = list);
    } catch (_) {
      // List refresh is best-effort; toggles surface their own errors.
    }
  }

  Future<void> _setSpeak(GroupParticipant p, bool allow) async {
    if (_speakBusy) return;
    final lang = context.read<LanguageController>();
    setState(() {
      _speakBusy = true;
      _participants = [
        for (final x in _participants)
          if (x.identity == p.identity)
            GroupParticipant(
              identity: x.identity,
              userId: x.userId,
              name: x.name,
              canPublish: allow,
              isSpeaking: x.isSpeaking,
            )
          else
            x,
      ];
    });
    try {
      await _api.adminGroupSpeak(p.userId, allow: allow);
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _speakBusy = false);
      _loadParticipants();
    }
  }

  Future<void> _setSpeakAll(bool allow) async {
    if (_speakBusy) return;
    final lang = context.read<LanguageController>();
    setState(() => _speakBusy = true);
    try {
      await _api.adminGroupSpeakAll(allow: allow);
      if (mounted) {
        showMessage(
          context,
          allow
              ? lang.t('সবাইকে কথা বলার অনুমতি দেওয়া হয়েছে।',
                  'Everyone can speak now.')
              : lang.t('সবার মাইক বন্ধ করা হয়েছে।', 'Everyone is muted now.'),
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _speakBusy = false);
      _loadParticipants();
    }
  }

  Future<void> _leave() async {
    _leaving = true;
    await _controller.endLocal();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _endGroup() async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'Group Call শেষ করবেন?',
      titleEn: 'End the Group Call?',
      bodyBn:
          'সবার জন্য কল শেষ হয়ে যাবে। শুধু নিজে বের হতে চাইলে Leave চাপুন।',
      bodyEn:
          'The call will end for everyone. Use Leave to only step out yourself.',
    );
    if (!ok || !mounted) return;
    _leaving = true;
    await _controller.requestEnd();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    // Admin's screen share wins over camera; user sees whichever admin
    // is publishing. Admin sees their own camera/screen preview.
    final track = widget.admin
        ? (_controller.localVideoTrack(lk.TrackSource.screenShareVideo) ??
            _controller.localVideoTrack())
        : _controller.remoteVideoTrack(preferScreen: true);
    final remotes = _controller.remoteParticipants;

    return GradientScaffold(
      appBar: AppBar(
        title: const Text('Group Call'),
        actions: [
          if (_inGroup)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: StatusPill(
                  label: lang.t('${remotes.length + 1} জন আছেন',
                      '${remotes.length + 1} in call'),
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
            if (_joining)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 14),
                      Text(lang.t('Group Call-এ যুক্ত হচ্ছেন…',
                          'Joining the Group Call…')),
                    ],
                  ),
                ),
              )
            else if (_error != null)
              Expanded(
                child: EmptyState(
                  icon: Icons.groups_outlined,
                  message: _error!,
                  onRetry: _join,
                ),
              )
            else if (!_inGroup)
              Expanded(
                child: EmptyState(
                  icon: Icons.groups_outlined,
                  message: lang.t(
                    'Group Call-এ যুক্ত নেই। Admin Live থেকে শুরু বা আবার যুক্ত হোন।',
                    'Not connected to the Group Call. Start or rejoin from Admin Live.',
                  ),
                ),
              )
            else ...[
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.34,
                child: LiveVideoSurface(
                  track: track,
                  waitingBn: widget.admin
                      ? 'ক্যামেরা/স্ক্রিন বন্ধ আছে। নিচের বাটনে চালু করুন।'
                      : 'Admin-এর ভিডিও আসছে…',
                  waitingEn: widget.admin
                      ? 'Camera/screen is off. Turn it on below.'
                      : "Admin's video is on its way…",
                ),
              ),
              if (!widget.admin) _speakStatus(lang),
              Expanded(
                child: widget.admin
                    ? _adminParticipants(lang)
                    : _userParticipants(lang, remotes),
              ),
              _controls(lang),
            ],
          ],
        ),
      ),
    );
  }

  Widget _speakStatus(LanguageController lang) {
    final canSpeak = _controller.canSpeak;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: (canSpeak ? AppColors.green : AppColors.electricBlue)
            .withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (canSpeak ? AppColors.green : AppColors.electricBlue)
              .withOpacity(0.45),
        ),
      ),
      child: Row(
        children: [
          Icon(canSpeak ? Icons.mic : Icons.mic_off,
              color: canSpeak ? AppColors.green : AppColors.electricBlue,
              size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              canSpeak
                  ? lang.t(
                      'Admin আপনাকে কথা বলার অনুমতি দিয়েছেন — মাইক চালু আছে।',
                      'Admin allowed you to speak — your mic is on.',
                    )
                  : lang.t(
                      'Admin অনুমতি দিলে কথা বলতে পারবেন।',
                      'You can speak when admin allows.',
                    ),
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _userParticipants(
      LanguageController lang, List<lk.RemoteParticipant> remotes) {
    if (remotes.isEmpty) {
      return Center(
        child: Text(
          lang.t('আর কেউ যুক্ত হননি এখনো।', 'No one else has joined yet.'),
          style: const TextStyle(color: AppColors.textMuted),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      children: [
        for (final p in remotes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: SpeakingName(
                name: p.name.isEmpty
                    ? lang.t('অংশগ্রহণকারী', 'Participant')
                    : p.name,
                speaking: _controller.isSpeaking(p),
                muted: p.isMuted,
              ),
            ),
          ),
      ],
    );
  }

  Widget _adminParticipants(LanguageController lang) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  lang.t('অংশগ্রহণকারী (${_participants.length})',
                      'Participants (${_participants.length})'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: _speakBusy ? null : () => _setSpeakAll(true),
                child: Text(lang.t('সবাইকে অনুমতি', 'Allow all')),
              ),
              TextButton(
                onPressed: _speakBusy ? null : () => _setSpeakAll(false),
                child: Text(lang.t('সবাইকে মিউট', 'Mute all')),
              ),
            ],
          ),
        ),
        Expanded(
          child: _participants.isEmpty
              ? Center(
                  child: Text(
                    lang.t('এখনো কেউ যুক্ত হননি।', 'No one has joined yet.'),
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  children: [
                    for (final p in _participants)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GlassCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: SpeakingName(
                                  name: p.name.isEmpty
                                      ? lang.t('অংশগ্রহণকারী', 'Participant')
                                      : p.name,
                                  speaking: p.isSpeaking,
                                  muted: !p.canPublish,
                                ),
                              ),
                              Text(
                                lang.t('কথা বলতে পারবেন', 'Can speak'),
                                style: const TextStyle(
                                    color: AppColors.textMuted, fontSize: 12),
                              ),
                              Switch(
                                value: p.canPublish,
                                onChanged:
                                    _speakBusy ? null : (v) => _setSpeak(p, v),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _controls(LanguageController lang) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          if (widget.admin || _controller.canSpeak)
            LiveControlButton(
              icon: _controller.micOn ? Icons.mic : Icons.mic_off,
              label: lang.t('মাইক', 'Mic'),
              active: _controller.micOn,
              onTap: () async {
                final ok = await _controller.toggleMic();
                if (!ok && mounted) {
                  showMessage(
                    context,
                    lang.t('মাইকের অনুমতি পাওয়া যায়নি।',
                        'Microphone permission denied.'),
                    error: true,
                  );
                }
              },
            ),
          if (widget.admin) ...[
            LiveControlButton(
              icon: _controller.cameraOn ? Icons.videocam : Icons.videocam_off,
              label: lang.t('ক্যামেরা', 'Camera'),
              active: _controller.cameraOn,
              onTap: () => _controller.toggleCamera(),
            ),
            LiveControlButton(
              icon: _controller.screenOn
                  ? Icons.screen_share
                  : Icons.stop_screen_share,
              label: lang.t('স্ক্রিন', 'Screen'),
              active: _controller.screenOn,
              onTap: () async {
                final ok = await _controller.toggleScreen();
                if (!ok && mounted) {
                  showMessage(
                    context,
                    lang.t('স্ক্রিন শেয়ারের অনুমতি দেওয়া হয়নি।',
                        'Screen-share permission was not given.'),
                    error: true,
                  );
                }
              },
            ),
          ],
          LiveControlButton(
            icon: _controller.speakerOn ? Icons.volume_up : Icons.volume_down,
            label: lang.t('স্পিকার', 'Speaker'),
            active: _controller.speakerOn,
            onTap: () => _controller.toggleSpeaker(),
          ),
          LiveControlButton(
            icon: Icons.logout,
            label: lang.t('Leave', 'Leave'),
            onTap: _leave,
          ),
          if (widget.admin)
            LiveControlButton(
              icon: Icons.call_end,
              label: lang.t('কল শেষ', 'End call'),
              danger: true,
              onTap: _endGroup,
            ),
        ],
      ),
    );
  }
}
