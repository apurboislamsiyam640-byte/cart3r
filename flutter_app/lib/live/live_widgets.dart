import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'live_controller.dart';

/// Shared pieces for the live screens: calm control buttons, the
/// reconnecting banner, end confirmation, speaking indicator, and the
/// remote-video surface with an honest placeholder.

/// SnackBar matching showMessage, for closures that must capture the
/// ScaffoldMessenger before an async gap.
SnackBar liveSnackBar(String message, {bool error = false}) {
  return SnackBar(
    content: Text(message),
    backgroundColor: error ? AppColors.danger : AppColors.navyCard,
  );
}

/// Round live control (mic / camera / speaker / flip / leave / end).
/// End uses a soft red; everything else stays in the app palette.
class LiveControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool danger;

  const LiveControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? AppColors.danger
        : active
            ? AppColors.green
            : Colors.white;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: danger
                  ? AppColors.danger.withOpacity(0.85)
                  : Colors.white.withOpacity(active ? 0.22 : 0.10),
              border: Border.all(
                color: danger
                    ? AppColors.danger
                    : color.withOpacity(active ? 0.8 : 0.25),
              ),
            ),
            child: Icon(icon, color: danger ? Colors.white : color, size: 25),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

/// Slim banner shown while LiveKit is reconnecting (network drop). The
/// session is NOT ended — LiveKit retries on its own.
class ReconnectBanner extends StatelessWidget {
  const ReconnectBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final controller = context.watch<LiveController>();
    if (!controller.isReconnecting) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      color: AppColors.orange.withOpacity(0.18),
      child: Row(
        children: [
          const SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: AppColors.orange),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              lang.t(
                'ইন্টারনেটের সমস্যা — আবার সংযোগের চেষ্টা চলছে, সেশন শেষ হয়নি।',
                'Connection problem — reconnecting, the session has not ended.',
              ),
              style: const TextStyle(fontSize: 12.5, color: AppColors.orange),
            ),
          ),
        ],
      ),
    );
  }
}

/// Confirm before ending a session for everyone (support/demo/group/
/// call). Leaving locally never needs this.
Future<bool> confirmLiveEnd(
  BuildContext context, {
  required String titleBn,
  required String titleEn,
  required String bodyBn,
  required String bodyEn,
}) async {
  final lang = context.read<LanguageController>();
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.navyCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(lang.t(titleBn, titleEn)),
      content: Text(lang.t(bodyBn, bodyEn)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(lang.t('না, থাক', 'No, keep it')),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger, foregroundColor: Colors.white),
          child: Text(lang.t('হ্যাঁ, শেষ করুন', 'Yes, end it')),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Small green dot + name, bright while the person is speaking.
class SpeakingName extends StatelessWidget {
  final String name;
  final bool speaking;
  final bool muted;

  const SpeakingName({
    super.key,
    required this.name,
    required this.speaking,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: speaking ? AppColors.green : Colors.white.withOpacity(0.25),
            boxShadow: speaking
                ? [
                    BoxShadow(
                        color: AppColors.green.withOpacity(0.8), blurRadius: 8)
                  ]
                : null,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: speaking ? FontWeight.w800 : FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        if (muted) ...[
          const SizedBox(width: 5),
          const Icon(Icons.mic_off, size: 14, color: AppColors.textMuted),
        ],
      ],
    );
  }
}

/// Remote screen/camera surface. When no track has arrived yet this
/// shows an honest waiting placeholder instead of a black box.
class LiveVideoSurface extends StatelessWidget {
  final lk.VideoTrack? track;
  final String waitingBn;
  final String waitingEn;
  final bool contain;

  const LiveVideoSurface({
    super.key,
    required this.track,
    required this.waitingBn,
    required this.waitingEn,
    this.contain = true,
  });

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final t = track;
    return Container(
      color: Colors.black,
      child: t == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hourglass_top,
                        size: 42, color: AppColors.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      lang.t(waitingBn, waitingEn),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            )
          : lk.VideoTrackRenderer(
              t,
              fit: contain
                  ? rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitContain
                  : rtc.RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            ),
    );
  }
}

/// "Live" entry card used on the Support screen (Start Support / Live
/// Demo / Group Call). English feature names, BN/EN explanation.
class LiveEntryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool live;

  /// Red unread-count badge next to the title (Messages card).
  final int badgeCount;

  const LiveEntryCard({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.live = false,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        onTap: onTap,
        borderColor: live ? AppColors.green.withOpacity(0.55) : null,
        child: Row(
          children: [
            IconTile(icon: icon, color: color, size: 42, iconSize: 21),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15)),
                      ),
                      if (live) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.green.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: AppColors.green.withOpacity(0.6)),
                          ),
                          child: const Text('LIVE',
                              style: TextStyle(
                                  color: AppColors.green,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900)),
                        ),
                      ],
                      if (badgeCount > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('$badgeCount',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
