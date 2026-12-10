import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../models/telegram_status.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'main_shell.dart';
import 'splash_screen.dart';

/// Decides, right after login / session restore, whether the Telegram
/// channel-join gate applies to this user. Admins are exempt; when the
/// gate is disabled in settings, or the server says the user already
/// joined, the app opens normally. Any network failure fails OPEN — a
/// user is never locked out of the app by a hiccup — and the whole check
/// is hard-capped at ~15 seconds so it can never spin forever. While the
/// check runs the splash spinner shows; the gate screen itself
/// re-verifies against the server, so a stale cached user object cannot
/// sneak past it.
class TelegramGate extends StatefulWidget {
  const TelegramGate({super.key});

  @override
  State<TelegramGate> createState() => _TelegramGateState();
}

enum _GatePhase { checking, gated, passed }

class _TelegramGateState extends State<TelegramGate> {
  _GatePhase _phase = _GatePhase.checking;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    if (user == null || user.isAdmin) {
      _pass();
      return;
    }
    try {
      // Hard overall cap: the two server calls below normally resolve in
      // well under a second each (ApiService also times out every request
      // at 20s), but the gate decision as a whole must never sit on the
      // splash spinner longer than ~15 seconds — after that, fail open.
      await _runCheck().timeout(const Duration(seconds: 15));
    } catch (_) {
      // Timeout or any unexpected error: fail open below.
    }
    // Still undecided (the check timed out): let the user in. A gate
    // hiccup must never become an endless loading screen.
    if (mounted && _phase == _GatePhase.checking) _pass();
  }

  Future<void> _runCheck() async {
    try {
      final api = context.read<ApiService>();
      final settings = await api.settings();
      if (!settings.telegramGateEnabled) {
        _pass();
        return;
      }
      final status = await api.telegramStatus();
      // A late answer — arriving after the overall timeout already let
      // the user in — must not yank them back to the gate.
      if (!mounted || _phase != _GatePhase.checking) return;
      setState(() =>
          _phase = status.joined ? _GatePhase.passed : _GatePhase.gated);
    } catch (_) {
      _pass();
    }
  }

  void _pass() {
    if (mounted) setState(() => _phase = _GatePhase.passed);
  }

  @override
  Widget build(BuildContext context) {
    return switch (_phase) {
      _GatePhase.checking => const SplashScreen(),
      _GatePhase.gated => TelegramGateScreen(onPassed: () {
          // Keep the cached user fresh (telegramJoined now true), then
          // enter the app — MainShell's launch popups run after the gate.
          context.read<AuthProvider>().refreshUser();
          _pass();
        }),
      _GatePhase.passed => const MainShell(),
    };
  }
}

/// The join gate itself — deliberately minimal: the Telegram logo, one
/// line, two buttons, a tiny logout. No skip, no back.
///
/// Flow: "চ্যানেলে জয়েন করুন" opens the BOT's deep link (which links the
/// user's Telegram account and, inside Telegram, walks them into the
/// channel with its own join button). Once linked, the same button opens
/// the channel directly. "ভেরিফাই" asks the server to check membership
/// via the Telegram Bot API; only the server can let the user through.
class TelegramGateScreen extends StatefulWidget {
  final VoidCallback onPassed;
  const TelegramGateScreen({super.key, required this.onPassed});

  @override
  State<TelegramGateScreen> createState() => _TelegramGateScreenState();
}

class _TelegramGateScreenState extends State<TelegramGateScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // Owner's animation palette: a fast, lively cycle red -> black -> white
  // -> light pink (~2s per full cycle) drives the halo glow, the verify
  // shimmer tint and the success burst. The logo stays Telegram blue.
  static const _red = Color(0xFFFF3B30);
  static const _black = Color(0xFF000000);
  static const _white = Color(0xFFFFFFFF);
  static const _pink = Color(0xFFF9A8D4);
  static const _telegramBlue = Color(0xFF229ED9);

  late final AnimationController _entrance;
  late final AnimationController _ambient;
  late final AnimationController _successAnim;

  late final TweenSequence<Color?> _cycle = TweenSequence<Color?>([
    TweenSequenceItem(
        tween: ColorTween(begin: _red, end: _black), weight: 1),
    TweenSequenceItem(
        tween: ColorTween(begin: _black, end: _white), weight: 1),
    TweenSequenceItem(
        tween: ColorTween(begin: _white, end: _pink), weight: 1),
    TweenSequenceItem(
        tween: ColorTween(begin: _pink, end: _red), weight: 1),
  ]);

  TelegramStatus? _status;
  bool _verifying = false;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..forward();
    _ambient = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2000))
      ..repeat();
    _successAnim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    WidgetsBinding.instance.addObserver(this);
    _loadStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _entrance.dispose();
    _ambient.dispose();
    _successAnim.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from Telegram (after Start / Join) refreshes the linked
    // state, so the Join button switches to the channel link on its own.
    if (state == AppLifecycleState.resumed) _loadStatus();
  }

  Future<void> _loadStatus() async {
    try {
      final status = await context.read<ApiService>().telegramStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Keep whatever we have; Verify will surface any real problem.
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // No app can handle the link (e.g. Telegram not installed): stay on
      // the gate screen; the Verify button explains the current state.
    }
  }

  void _onJoinPressed() {
    final status = _status;
    final channelUrl = status?.channelUrl ?? 'https://t.me/dataentrywork640';
    // Not linked yet: the bot deep link does the linking AND walks the
    // user into the channel. Already linked: straight to the channel.
    final url = (status?.linked ?? false)
        ? channelUrl
        : (status?.botStartUrl ?? channelUrl);
    _openExternal(url);
  }

  Future<void> _onVerifyPressed() async {
    if (_verifying || _success) return;
    final lang = context.read<LanguageController>();
    setState(() => _verifying = true);
    try {
      final result = await context.read<ApiService>().telegramVerify();
      if (!mounted) return;
      if (result.joined) {
        setState(() {
          _verifying = false;
          _success = true;
        });
        _successAnim.forward();
        await Future.delayed(const Duration(milliseconds: 1000));
        if (mounted) widget.onPassed();
        return;
      }
      if (result.reason == 'not_linked') _loadStatus();
      showMessage(context, _reasonText(lang, result.reason), error: true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } catch (_) {
      // Unexpected (non-API) failure: still answer the user — the
      // finally below always releases the Verify spinner.
      if (mounted) showMessage(context, _reasonText(lang, null), error: true);
    } finally {
      if (mounted && !_success) setState(() => _verifying = false);
    }
  }

  String _reasonText(LanguageController lang, String? reason) {
    return switch (reason) {
      'not_linked' => lang.t(
          'আগে "চ্যানেলে জয়েন করুন" চেপে Telegram বটে Start করুন।',
          'First tap "Join Channel" and press Start in the Telegram bot.'),
      'not_member' => lang.t(
          'আপনি এখনো চ্যানেলে জয়েন করেননি। জয়েন করে আবার ভেরিফাই করুন।',
          'You have not joined the channel yet. Join, then verify again.'),
      'bot_not_configured' || 'bot_not_admin' => lang.t(
          'Telegram যাচাই এখনো চালু হয়নি। অনুগ্রহ করে পরে আবার চেষ্টা করুন।',
          'Telegram verification is not active yet. Please try again later.'),
      _ => lang.t(
          'যাচাই করা যায়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন।',
          'Could not verify. Check your connection and try again.'),
    };
  }

  /// Staggered entrance: each group fades in while sliding up.
  Widget _staggered(int index, Widget child) {
    final start = index * 0.18;
    final anim = CurvedAnimation(
      parent: _entrance,
      curve: Interval(start, start + 0.55, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, c) => Opacity(
        opacity: anim.value,
        child:
            Transform.translate(offset: Offset(0, 26 * (1 - anim.value)), child: c),
      ),
      child: child,
    );
  }

  Widget _logo() {
    final logoCircle = SizedBox(
      width: 104,
      height: 104,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF229ED9), // Telegram blue
        ),
        child: Center(
          child: Transform.rotate(
            angle: -0.35,
            child: const Icon(Icons.send, color: Colors.white, size: 50),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _ambient,
      builder: (context, child) {
        final v = _ambient.value;
        final color = _cycle.evaluate(_ambient) ?? _white;
        final pulse = 1 + 0.09 * math.sin(2 * math.pi * v);
        final bob = 3.0 * math.sin(2 * math.pi * v);
        final tilt = 0.05 * math.sin(2 * math.pi * v + 1.0);
        return SizedBox(
          width: 170,
          height: 170,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer halo ring, breathing with the color cycle.
              Transform.scale(
                scale: pulse * 1.24,
                child: Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: color.withOpacity(0.30), width: 2),
                  ),
                ),
              ),
              // Inner glow.
              Transform.scale(
                scale: pulse,
                child: Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                    boxShadow: [
                      BoxShadow(
                        color: color.withOpacity(0.35),
                        blurRadius: 30,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                ),
              ),
              // The logo itself gently floats.
              Transform.translate(
                offset: Offset(0, bob),
                child: Transform.rotate(angle: tilt, child: child),
              ),
            ],
          ),
        );
      },
      child: logoCircle,
    );
  }

  Widget _verifyButton(LanguageController lang) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        return Stack(
          children: [
            GradientButton(
              label: lang.t('ভেরিফাই', 'Verify'),
              icon: Icons.verified,
              loading: _verifying,
              onPressed: _verifying ? null : _onVerifyPressed,
            ),
            // Shimmer sweep riding the same color cycle (white <-> pink).
            if (!_verifying)
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedBuilder(
                      animation: _ambient,
                      builder: (context, _) {
                        final v = _ambient.value;
                        final x = v * (w + 140) - 70;
                        final tint = Color.lerp(_white, _pink,
                            0.5 + 0.5 * math.sin(2 * math.pi * v))!;
                        return Transform.translate(
                          offset: Offset(x, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 56,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    tint.withOpacity(0.30),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _successOverlay() {
    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.navy.withOpacity(0.55),
        child: Center(
          child: AnimatedBuilder(
            animation: _successAnim,
            builder: (context, _) {
              final v = _successAnim.value;
              final color = _cycle.evaluate(_successAnim) ?? _white;
              final pop = Curves.elasticOut.transform(v.clamp(0.0, 1.0));
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Expanding burst ring in the cycle colors.
                  Transform.scale(
                    scale: 0.5 + v * 1.5,
                    child: Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: color.withOpacity(1 - v), width: 3),
                      ),
                    ),
                  ),
                  // Checkmark pop.
                  Transform.scale(
                    scale: pop,
                    child: Container(
                      width: 92,
                      height: 92,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.green,
                      ),
                      child: const Icon(Icons.check,
                          color: Colors.white, size: 52),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return PopScope(
      canPop: false,
      child: GradientScaffold(
        body: SafeArea(
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(),
                    _staggered(0, _logo()),
                    const SizedBox(height: 28),
                    _staggered(
                      1,
                      Text(
                        lang.t('আমাদের Telegram চ্যানেলে জয়েন করুন',
                            'Join our Telegram channel'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const Spacer(),
                    _staggered(
                      2,
                      Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: OutlinedButton.icon(
                              onPressed: _onJoinPressed,
                              icon: const Icon(Icons.send, size: 19),
                              label: Text(
                                  lang.t('চ্যানেলে জয়েন করুন', 'Join Channel'),
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(
                                    color: _telegramBlue, width: 1.6),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _verifyButton(lang),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () =>
                          context.read<AuthProvider>().logout(),
                      child: Text(
                        lang.t('লগআউট', 'Log out'),
                        style: const TextStyle(
                            color: AppColors.textMuted, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ),
              if (_success) _successOverlay(),
            ],
          ),
        ),
      ),
    );
  }
}
