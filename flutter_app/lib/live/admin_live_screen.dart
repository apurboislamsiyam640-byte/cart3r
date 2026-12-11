import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'admin_live_view.dart';
import 'demo_watch_screen.dart';
import 'group_call_screen.dart';
import 'live_api.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// Admin Live hub: waiting support sessions (join / end), Live Demo
/// start/stop, Group Call start/stop with participant speak toggles.
/// Polls every 5s while open. Joining/starting connects the shared
/// [LiveController] first, then pushes the session screen; leaving that
/// screen keeps the session (shell pill) until End.
class AdminLiveScreen extends StatefulWidget {
  const AdminLiveScreen({super.key});

  @override
  State<AdminLiveScreen> createState() => _AdminLiveScreenState();
}

class _AdminLiveScreenState extends State<AdminLiveScreen> {
  Timer? _poll;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<SupportSession> _sessions = const [];
  bool _demoActive = false;
  bool _groupActive = false;
  List<GroupParticipant> _participants = const [];

  LiveController get _controller => LiveController.instance;
  LiveApi get _api => LiveApi(context.read<ApiService>());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onController);
    _load();
    _poll =
        Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (mounted) setState(() {});
  }

  Future<void> _load({bool silent = false}) async {
    final lang = context.read<LanguageController>();
    try {
      final sessions = await _api.adminSupportSessions();
      final demo = await _api.adminDemo();
      final group = await _api.adminGroup();
      var participants = _participants;
      if (group.active) {
        try {
          participants = await _api.adminGroupParticipants();
        } catch (_) {
          // Keep the previous list on a transient failure.
        }
      } else {
        participants = const [];
      }
      if (mounted) {
        setState(() {
          _sessions = sessions;
          _demoActive = demo.active;
          _groupActive = group.active;
          _participants = participants;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _error = liveErrorMessage(e, lang);
        });
      }
    }
  }

  bool _busyOther(LiveKind kind, [String? sessionId]) =>
      _controller.isActive &&
      !(_controller.kind == kind &&
          (sessionId == null || _controller.sessionId == sessionId));

  void _showBusy() {
    final lang = context.read<LanguageController>();
    showMessage(
      context,
      lang.t(
        'আগে চলমান লাইভ সেশনটি শেষ বা Leave করুন।',
        'End or leave the current live session first.',
      ),
      error: true,
    );
  }

  // ---------------------------------------------------------- support
  Future<void> _joinSupport(SupportSession session) async {
    if (_busy) return;
    final lang = context.read<LanguageController>();
    if (_controller.isActive &&
        _controller.kind == LiveKind.supportAdmin &&
        _controller.sessionId == session.id) {
      _openSupportView(session);
      return;
    }
    if (_busyOther(LiveKind.supportAdmin, session.id)) {
      _showBusy();
      return;
    }
    setState(() => _busy = true);
    try {
      final join = await _api.adminJoinSupport(session.id);
      if (!join.hasGrant) throw const ApiException('live grant missing', 503);
      await _controller.connect(
        kind: LiveKind.supportAdmin,
        url: join.url,
        token: join.token,
        sessionId: session.id,
        peerName: session.userName,
        publishMic: true,
        fgsTitle: lang.t('Support চলছে', 'Support active'),
        fgsBody: lang.t(
          '${session.userName}-এর স্ক্রিন দেখছেন — শেষ করতে End চাপুন।',
          "Watching ${session.userName}'s screen — tap End to finish.",
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        endAction: () => _api.adminEndSupport(session.id),
        reopenBuilder: (_) => AdminLiveViewScreen(
            sessionId: session.id, userName: session.userName),
      );
      if (mounted) _openSupportView(session);
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _load(silent: true);
    }
  }

  void _openSupportView(SupportSession session) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminLiveViewScreen(
            sessionId: session.id, userName: session.userName),
      ),
    );
  }

  Future<void> _endSupport(SupportSession session) async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'সেশন শেষ করবেন?',
      titleEn: 'End the session?',
      bodyBn: '${session.userName}-এর স্ক্রিন শেয়ার বন্ধ হয়ে যাবে।',
      bodyEn: "${session.userName}'s screen share will stop.",
    );
    if (!ok || !mounted) return;
    final lang = context.read<LanguageController>();
    try {
      if (_controller.isActive &&
          _controller.kind == LiveKind.supportAdmin &&
          _controller.sessionId == session.id) {
        await _controller.requestEnd();
      } else {
        await _api.adminEndSupport(session.id);
      }
      if (mounted) {
        showMessage(context, lang.t('সেশন শেষ হয়েছে।', 'Session ended.'));
      }
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    }
    _load(silent: true);
  }

  // -------------------------------------------------------------- demo
  Future<void> _startOrJoinDemo() async {
    if (_busy) return;
    final lang = context.read<LanguageController>();
    if (_controller.isActive && _controller.kind == LiveKind.demoAdmin) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const DemoWatchScreen(admin: true)));
      return;
    }
    if (_busyOther(LiveKind.demoAdmin)) {
      _showBusy();
      return;
    }
    setState(() => _busy = true);
    var createdDemo = false;
    try {
      // Consent before creating the event, same as user support.
      final consent = await _controller.requestScreenConsent();
      if (!consent) {
        if (mounted) {
          showMessage(
            context,
            lang.t('স্ক্রিন শেয়ারের অনুমতি দেওয়া হয়নি, Demo শুরু হয়নি।',
                'Screen-share permission was not given; the demo did not start.'),
            error: true,
          );
        }
        return;
      }
      final join =
          _demoActive ? await _api.adminDemo() : await _api.adminStartDemo();
      createdDemo = !_demoActive;
      if (!join.hasGrant) throw const ApiException('live grant missing', 503);
      await _controller.connect(
        kind: LiveKind.demoAdmin,
        url: join.url,
        token: join.token,
        sessionId: join.id,
        publishMic: true,
        publishScreen: true,
        screenConsentGranted: true,
        fgsTitle: 'Live Demo চলছে / Live Demo active',
        fgsBody: lang.t(
          'সবাই আপনার স্ক্রিন দেখতে পাচ্ছেন — শেষ করতে End চাপুন।',
          'Everyone can see your screen — tap End to finish.',
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        endAction: () => _api.adminEndDemo(),
        reopenBuilder: (_) => const DemoWatchScreen(admin: true),
      );
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const DemoWatchScreen(admin: true)));
      }
    } catch (e) {
      // Connect failed after creating the event: end it so users do
      // not see a demo with nobody in it.
      if (createdDemo && !_controller.isActive) {
        try {
          await _api.adminEndDemo();
        } catch (_) {
          // Best effort.
        }
      }
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _load(silent: true);
    }
  }

  Future<void> _endDemo() async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'Live Demo শেষ করবেন?',
      titleEn: 'End the Live Demo?',
      bodyBn: 'সবার দেখা বন্ধ হয়ে যাবে।',
      bodyEn: 'Watching will stop for everyone.',
    );
    if (!ok || !mounted) return;
    final lang = context.read<LanguageController>();
    try {
      if (_controller.isActive && _controller.kind == LiveKind.demoAdmin) {
        await _controller.requestEnd();
      } else {
        await _api.adminEndDemo();
      }
      if (mounted) {
        showMessage(
            context, lang.t('Live Demo শেষ হয়েছে।', 'Live Demo ended.'));
      }
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    }
    _load(silent: true);
  }

  // ------------------------------------------------------------- group
  Future<void> _startOrJoinGroup() async {
    if (_busy) return;
    final lang = context.read<LanguageController>();
    if (_controller.isActive && _controller.kind == LiveKind.groupAdmin) {
      Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => const GroupCallScreen(admin: true)));
      return;
    }
    if (_busyOther(LiveKind.groupAdmin)) {
      _showBusy();
      return;
    }
    setState(() => _busy = true);
    var createdGroup = false;
    try {
      final join =
          _groupActive ? await _api.adminGroup() : await _api.adminStartGroup();
      createdGroup = !_groupActive;
      if (!join.hasGrant) throw const ApiException('live grant missing', 503);
      final result = await _controller.connect(
        kind: LiveKind.groupAdmin,
        url: join.url,
        token: join.token,
        sessionId: join.id,
        publishMic: true,
        publishCamera: true,
        fgsTitle: 'Group Call চলছে / Group Call active',
        fgsBody: lang.t(
          'Group Call চলছে — শেষ করতে End চাপুন।',
          'Group Call is on — tap End to finish.',
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        endAction: () => _api.adminEndGroup(),
        reopenBuilder: (_) => const GroupCallScreen(admin: true),
      );
      if (mounted && result.cameraPermissionDenied) {
        showMessage(
          context,
          lang.t('ক্যামেরার অনুমতি পাওয়া যায়নি — শুধু কথা যাবে।',
              'Camera permission denied — voice only.'),
        );
      }
      if (mounted) {
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => const GroupCallScreen(admin: true)));
      }
    } catch (e) {
      if (createdGroup && !_controller.isActive) {
        try {
          await _api.adminEndGroup();
        } catch (_) {
          // Best effort.
        }
      }
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
      _load(silent: true);
    }
  }

  Future<void> _endGroup() async {
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'Group Call শেষ করবেন?',
      titleEn: 'End the Group Call?',
      bodyBn: 'সবার জন্য কল শেষ হয়ে যাবে।',
      bodyEn: 'The call will end for everyone.',
    );
    if (!ok || !mounted) return;
    final lang = context.read<LanguageController>();
    try {
      if (_controller.isActive && _controller.kind == LiveKind.groupAdmin) {
        await _controller.requestEnd();
      } else {
        await _api.adminEndGroup();
      }
      if (mounted) {
        showMessage(
            context, lang.t('Group Call শেষ হয়েছে।', 'Group Call ended.'));
      }
    } catch (e) {
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    }
    _load(silent: true);
  }

  Future<void> _setSpeak(GroupParticipant p, bool allow) async {
    final lang = context.read<LanguageController>();
    setState(() {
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
    }
    _load(silent: true);
  }

  Future<void> _setSpeakAll(bool allow) async {
    final lang = context.read<LanguageController>();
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
    }
    _load(silent: true);
  }

  String _waitingText(LanguageController lang, DateTime? since) {
    if (since == null) return '';
    final diff = DateTime.now().difference(since);
    if (diff.inMinutes < 1) {
      return lang.t('এইমাত্র', 'just now');
    }
    if (diff.inMinutes < 60) {
      return lang.t('${diff.inMinutes} মিনিট ধরে অপেক্ষা',
          'waiting ${diff.inMinutes} min');
    }
    return lang.t(
        '${diff.inHours} ঘণ্টা ধরে অপেক্ষা', 'waiting ${diff.inHours} h');
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(
        title: const Text('Live'),
        actions: [
          IconButton(
            onPressed: _loading ? null : () => _load(),
            icon: const Icon(Icons.refresh),
            tooltip: lang.t('রিফ্রেশ', 'Refresh'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const ReconnectBanner(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          onRetry: _load,
                        )
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              _supportSection(lang),
                              const SizedBox(height: 20),
                              _demoSection(lang),
                              const SizedBox(height: 20),
                              _groupSection(lang),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _supportSection(LanguageController lang) {
    return FadeSlideIn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: lang.t('Support সেশন (${_sessions.length})',
                'Support sessions (${_sessions.length})'),
          ),
          const SizedBox(height: 10),
          if (_sessions.isEmpty)
            GlassCard(
              child: Text(
                lang.t(
                  'এখন কেউ Support-এর জন্য অপেক্ষা করছেন না। কেউ Start Support চাপলে এখানে দেখা যাবে।',
                  'Nobody is waiting for Support right now. When someone taps Start Support, they will appear here.',
                ),
                style: const TextStyle(color: AppColors.textMuted),
              ),
            )
          else
            for (final session in _sessions)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GlassCard(
                  borderColor: session.isWaiting
                      ? AppColors.orange.withOpacity(0.55)
                      : AppColors.green.withOpacity(0.5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          IconTile(
                            icon: Icons.screen_share_outlined,
                            color: session.isWaiting
                                ? AppColors.orange
                                : AppColors.green,
                            size: 40,
                            iconSize: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  session.userName.isEmpty
                                      ? lang.t('ইউজার', 'User')
                                      : session.userName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  [
                                    if (session.userNo != null)
                                      'User ID: #${session.userNo}',
                                    session.isWaiting
                                        ? lang.t('অপেক্ষা করছেন', 'Waiting')
                                        : lang.t('সেশন চলছে', 'In session'),
                                    _waitingText(lang,
                                        session.startedAt ?? session.createdAt),
                                  ].where((s) => s.isNotEmpty).join(' • '),
                                  style: const TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            onPressed:
                                _busy ? null : () => _endSupport(session),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppColors.danger),
                            ),
                            icon: const Icon(Icons.call_end,
                                size: 16, color: AppColors.danger),
                            label: Text(lang.t('শেষ করুন', 'End'),
                                style:
                                    const TextStyle(color: AppColors.danger)),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            onPressed:
                                _busy ? null : () => _joinSupport(session),
                            icon:
                                const Icon(Icons.visibility_outlined, size: 17),
                            label: Text(
                              _controller.isActive &&
                                      _controller.kind ==
                                          LiveKind.supportAdmin &&
                                      _controller.sessionId == session.id
                                  ? lang.t('খুলুন', 'Open')
                                  : lang.t('Join করুন', 'Join'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _demoSection(LanguageController lang) {
    final inDemo =
        _controller.isActive && _controller.kind == LiveKind.demoAdmin;
    return FadeSlideIn(
      delay: const Duration(milliseconds: 60),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Live Demo'),
          const SizedBox(height: 10),
          GlassCard(
            borderColor: _demoActive ? AppColors.green.withOpacity(0.55) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                        icon: Icons.live_tv_outlined,
                        color: AppColors.purpleBright,
                        size: 40,
                        iconSize: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _demoActive
                            ? lang.t(
                                'Demo চলছে — সবাই আপনার স্ক্রিন দেখতে পাচ্ছেন।',
                                'Demo is live — everyone can see your screen.')
                            : lang.t(
                                'আপনার স্ক্রিন ও কথা সবাই দেখতে/শুনতে পাবেন। দর্শকরা শুধু দেখবেন।',
                                'Everyone can see your screen and hear you. Viewers only watch.'),
                        style: const TextStyle(height: 1.4),
                      ),
                    ),
                    if (_demoActive)
                      const StatusPill(label: 'LIVE', color: AppColors.green),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_demoActive) ...[
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _endDemo,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.danger),
                        ),
                        icon: const Icon(Icons.call_end,
                            size: 16, color: AppColors.danger),
                        label: Text(lang.t('Demo শেষ', 'End demo'),
                            style: const TextStyle(color: AppColors.danger)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _startOrJoinDemo,
                      icon: Icon(
                          inDemo ? Icons.open_in_new : Icons.play_arrow_rounded,
                          size: 17),
                      label: Text(inDemo
                          ? lang.t('খুলুন', 'Open')
                          : _demoActive
                              ? lang.t('আবার যুক্ত হোন', 'Rejoin')
                              : lang.t('Demo শুরু করুন', 'Start demo')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupSection(LanguageController lang) {
    final inGroup =
        _controller.isActive && _controller.kind == LiveKind.groupAdmin;
    return FadeSlideIn(
      delay: const Duration(milliseconds: 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Group Call'),
          const SizedBox(height: 10),
          GlassCard(
            borderColor:
                _groupActive ? AppColors.green.withOpacity(0.55) : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                        icon: Icons.groups_outlined,
                        color: AppColors.electricBlue,
                        size: 40,
                        iconSize: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _groupActive
                            ? lang.t(
                                'Group Call চলছে — ${_participants.length} জন যুক্ত আছেন। কে কথা বলতে পারবেন, নিচে ঠিক করুন।',
                                'Group Call is live — ${_participants.length} joined. Choose who can speak below.')
                            : lang.t(
                                'সবার সঙ্গে গ্রুপ কল। কে কথা বলতে পারবেন, সেটা আপনার হাতে।',
                                'Group call with everyone. You control who can speak.'),
                        style: const TextStyle(height: 1.4),
                      ),
                    ),
                    if (_groupActive)
                      const StatusPill(label: 'LIVE', color: AppColors.green),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_groupActive) ...[
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _endGroup,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.danger),
                        ),
                        icon: const Icon(Icons.call_end,
                            size: 16, color: AppColors.danger),
                        label: Text(lang.t('কল শেষ', 'End call'),
                            style: const TextStyle(color: AppColors.danger)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _startOrJoinGroup,
                      icon: Icon(
                          inGroup
                              ? Icons.open_in_new
                              : Icons.play_arrow_rounded,
                          size: 17),
                      label: Text(inGroup
                          ? lang.t('খুলুন', 'Open')
                          : _groupActive
                              ? lang.t('আবার যুক্ত হোন', 'Rejoin')
                              : lang.t(
                                  'Group Call শুরু করুন', 'Start group call')),
                    ),
                  ],
                ),
                if (_groupActive) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          lang.t('অংশগ্রহণকারী', 'Participants'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _setSpeakAll(true),
                        child: Text(lang.t('সবাইকে অনুমতি', 'Allow all')),
                      ),
                      TextButton(
                        onPressed: () => _setSpeakAll(false),
                        child: Text(lang.t('সবাইকে মিউট', 'Mute all')),
                      ),
                    ],
                  ),
                  if (_participants.isEmpty)
                    Text(
                      lang.t('এখনো কেউ যুক্ত হননি।', 'No one has joined yet.'),
                      style: const TextStyle(color: AppColors.textMuted),
                    )
                  else
                    for (final p in _participants)
                      Row(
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
                            onChanged: (v) => _setSpeak(p, v),
                          ),
                        ],
                      ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
