import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/fade_slide_in.dart';
import 'live_api.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// User side of live support: the user starts it, shares their screen
/// and voice with the admin, and can end it at any time. Leaving this
/// screen does NOT end the session (controller singleton + shell pill);
/// only End (here, pill, or the notification) does.
class LiveSupportScreen extends StatefulWidget {
  const LiveSupportScreen({super.key});

  @override
  State<LiveSupportScreen> createState() => _LiveSupportScreenState();
}

class _LiveSupportScreenState extends State<LiveSupportScreen> {
  bool _busy = false;
  bool _wasActive = false;
  bool _endedByMe = false;

  LiveController get _controller => LiveController.instance;
  bool get _inSupport =>
      _controller.isActive && _controller.kind == LiveKind.supportUser;

  @override
  void initState() {
    super.initState();
    _wasActive = _inSupport;
    _controller.addListener(_onController);
  }

  @override
  void dispose() {
    _controller.removeListener(_onController);
    super.dispose();
  }

  void _onController() {
    if (!mounted) return;
    if (_inSupport) _wasActive = true;
    // Session ended from the other side (admin ended it / server cut it)
    // while this screen is open: say so plainly, once.
    if (_wasActive && !_inSupport && !_endedByMe && !_busy) {
      _wasActive = false;
      final lang = context.read<LanguageController>();
      showMessage(
        context,
        lang.t('Support সেশন শেষ হয়েছে।', 'The support session has ended.'),
      );
    }
    setState(() {});
  }

  Future<void> _start() async {
    if (_busy) return;
    final lang = context.read<LanguageController>();
    final api = LiveApi(context.read<ApiService>());
    if (_controller.isActive && !_inSupport) {
      showMessage(
        context,
        lang.t(
          'আগে চলমান লাইভ সেশনটি শেষ করুন, তারপর Support শুরু করুন।',
          'End the current live session first, then start Support.',
        ),
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    String? createdSessionId;
    try {
      // Screen consent BEFORE creating the server session, so declining
      // the system dialog never leaves a phantom waiting session.
      final consent = await _controller.requestScreenConsent();
      if (!consent) {
        if (mounted) {
          showMessage(
            context,
            lang.t(
              'স্ক্রিন শেয়ারের অনুমতি দেওয়া হয়নি, তাই Support শুরু হয়নি।',
              'Screen-share permission was not given, so Support did not start.',
            ),
            error: true,
          );
        }
        return;
      }
      final join = await api.startSupport();
      if (!join.hasGrant || join.id == null) {
        throw const ApiException('live grant missing', 503);
      }
      final sessionId = join.id!;
      createdSessionId = sessionId;
      final result = await _controller.connect(
        kind: LiveKind.supportUser,
        url: join.url,
        token: join.token,
        sessionId: sessionId,
        publishMic: true,
        publishScreen: true,
        screenConsentGranted: true,
        fgsTitle: lang.t('Support চলছে', 'Support active'),
        fgsBody: lang.t(
          'Admin আপনার স্ক্রিন দেখতে পাচ্ছেন — শেষ করতে End চাপুন।',
          'Admin can see your screen — tap End to finish.',
        ),
        fgsEndLabel: lang.t('শেষ করুন', 'End'),
        endAction: () => api.endSupport(sessionId),
        reopenBuilder: (_) => const LiveSupportScreen(),
      );
      _wasActive = true;
      if (mounted && result.micPermissionDenied) {
        showMessage(
          context,
          lang.t(
            'মাইকের অনুমতি পাওয়া যায়নি — Admin স্ক্রিন দেখতে পাবেন, কিন্তু আপনার কথা শুনতে পাবেন না। নিচের মাইক বাটনে আবার চেষ্টা করা যাবে।',
            'Microphone permission was denied — admin can see your screen but cannot hear you. You can retry with the mic button below.',
          ),
        );
      }
    } on LiveBusyException {
      if (mounted) {
        showMessage(
          context,
          lang.t('আগে চলমান লাইভ সেশনটি শেষ করুন।',
              'End the current live session first.'),
          error: true,
        );
      }
    } catch (e) {
      // Connect failed after the server session was created: end it so
      // admin does not see a phantom waiting session.
      if (createdSessionId != null && !_inSupport) {
        try {
          await api.endSupport(createdSessionId);
        } catch (_) {
          // Best effort; server expiry is the backstop.
        }
      }
      if (mounted) showMessage(context, liveErrorMessage(e, lang), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _end() async {
    final lang = context.read<LanguageController>();
    final ok = await confirmLiveEnd(
      context,
      titleBn: 'Support শেষ করবেন?',
      titleEn: 'End Support?',
      bodyBn: 'Admin আর আপনার স্ক্রিন দেখতে পাবেন না।',
      bodyEn: 'Admin will no longer see your screen.',
    );
    if (!ok || !mounted) return;
    _endedByMe = true;
    await _controller.requestEnd();
    if (mounted) {
      showMessage(context, lang.t('Support শেষ হয়েছে।', 'Support has ended.'));
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return GradientScaffold(
      appBar: AppBar(title: const Text('Start Support')),
      body: SafeArea(
        child: Column(
          children: [
            const ReconnectBanner(),
            Expanded(
              child: _inSupport ? _activeView(lang) : _explainView(lang),
            ),
          ],
        ),
      ),
    );
  }

  Widget _explainView(LanguageController lang) {
    final otherLive = _controller.isActive && !_inSupport;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FadeSlideIn(
          child: GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(
                        icon: Icons.support_agent,
                        color: AppColors.purpleBright,
                        size: 46,
                        iconSize: 23),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        lang.t('লাইভ সাপোর্ট', 'Live support'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _point(
                  Icons.screen_share_outlined,
                  lang.t(
                    'Start চাপলে Android অনুমতি চাইবে। অনুমতি দিলে Admin আপনার স্ক্রিন দেখতে পাবেন এবং আপনার কথা শুনতে পাবেন — যাতে সমস্যাটা সরাসরি দেখে সমাধান করতে পারেন।',
                    'When you tap Start, Android will ask for permission. If you allow it, admin can see your screen and hear your voice — so they can see the problem directly and fix it.',
                  ),
                ),
                _point(
                  Icons.notifications_active_outlined,
                  lang.t(
                    'সেশন চলার সময় উপরে একটি নোটিফিকেশন দেখা যাবে। সেখান থেকেও যেকোনো সময় End করে শেষ করা যাবে।',
                    'A notification stays visible while the session runs. You can end it from there at any time.',
                  ),
                ),
                _point(
                  Icons.lock_outline,
                  lang.t(
                    'পাসওয়ার্ড বা ব্যাংকিংয়ের মতো সুরক্ষিত স্ক্রিন Admin-এর কাছে কালো দেখায়। তবু সংবেদনশীল কিছু খোলার আগে সেশন শেষ করে নিন।',
                    'Secure screens like passwords or banking appear black to admin. Still, end the session before opening anything sensitive.',
                  ),
                ),
                _point(
                  Icons.exit_to_app_outlined,
                  lang.t(
                    'এই স্ক্রিন থেকে বের হয়ে অন্য কাজ করা যাবে — সেশন চলতে থাকবে। নিচের ছোট বাটন থেকে আবার ফিরে আসা যাবে।',
                    'You can leave this screen and do other work — the session keeps running. Use the small button at the bottom to come back.',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (otherLive)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              lang.t(
                'এখন অন্য একটি লাইভ সেশন চলছে। সেটি শেষ করে তারপর Support শুরু করুন।',
                'Another live session is running now. End it first, then start Support.',
              ),
              style: const TextStyle(color: AppColors.orange),
            ),
          ),
        GradientButton(
          label: 'Start Support',
          icon: Icons.play_arrow_rounded,
          loading: _busy,
          onPressed: _busy || otherLive ? null : _start,
        ),
      ],
    );
  }

  Widget _point(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: AppColors.electricBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(height: 1.45, fontSize: 13.5)),
          ),
        ],
      ),
    );
  }

  Widget _activeView(LanguageController lang) {
    final adminJoined = _controller.hasRemote;
    final adminName =
        adminJoined ? _controller.remoteParticipants.first.name : '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FadeSlideIn(
          child: GlassCard(
            borderColor: AppColors.green.withOpacity(0.5),
            child: Column(
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.green.withOpacity(0.15),
                    border: Border.all(color: AppColors.green.withOpacity(0.6)),
                  ),
                  child: const Icon(Icons.screen_share,
                      color: AppColors.green, size: 30),
                ),
                const SizedBox(height: 14),
                Text(
                  adminJoined
                      ? lang.t('Admin যুক্ত হয়েছেন', 'Admin has joined')
                      : lang.t(
                          'Admin-এর জন্য অপেক্ষা চলছে…', 'Waiting for admin…'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  adminJoined
                      ? lang.t(
                          '${adminName.isEmpty ? 'Admin' : adminName} আপনার স্ক্রিন দেখছেন। কথা বলুন, সমস্যাটা দেখান।',
                          '${adminName.isEmpty ? 'Admin' : adminName} is watching your screen. Talk and show the problem.',
                        )
                      : lang.t(
                          'আপনার স্ক্রিন শেয়ার চালু আছে। Admin যুক্ত হলেই এখানে দেখা যাবে। এই স্ক্রিন থেকে বের হয়ে কাজও করা যাবে — সেশন চলতে থাকবে।',
                          'Your screen share is on. You will see it here when admin joins. You can leave this screen and keep working — the session stays on.',
                        ),
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(color: AppColors.textMuted, height: 1.45),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    StatusPill(
                      label: _controller.screenOn
                          ? lang.t('স্ক্রিন শেয়ার চালু', 'Screen sharing on')
                          : lang.t('স্ক্রিন শেয়ার বন্ধ', 'Screen sharing off'),
                      color: _controller.screenOn
                          ? AppColors.green
                          : AppColors.orange,
                    ),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: _controller.micOn
                          ? lang.t('মাইক চালু', 'Mic on')
                          : lang.t('মাইক বন্ধ', 'Mic off'),
                      color: _controller.micOn
                          ? AppColors.green
                          : AppColors.textMuted,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            LiveControlButton(
              icon: _controller.micOn ? Icons.mic : Icons.mic_off,
              label: lang.t('মাইক', 'Mic'),
              active: _controller.micOn,
              onTap: () async {
                final ok = await _controller.toggleMic();
                if (!ok && mounted) {
                  showMessage(
                    context,
                    lang.t(
                      'মাইকের অনুমতি পাওয়া যায়নি। ফোনের Settings থেকে অনুমতি দিন।',
                      'Microphone permission denied. Allow it from phone Settings.',
                    ),
                    error: true,
                  );
                }
              },
            ),
            LiveControlButton(
              icon: Icons.call_end,
              label: lang.t('শেষ করুন', 'End'),
              danger: true,
              onTap: _end,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          lang.t(
            'মনে রাখুন: উপরের নোটিফিকেশন থেকেও যেকোনো সময় সেশন শেষ করা যায়।',
            'Remember: you can end the session any time from the notification above.',
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
        ),
      ],
    );
  }
}
