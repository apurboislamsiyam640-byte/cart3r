import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import 'live_controller.dart';
import 'live_widgets.dart';

/// Calm global pill shown in the shell while a live session runs, so
/// leaving the session screen never loses it: tap to go back, End to
/// finish (with confirmation). Deliberately not scary-red — the
/// session is user-started and the notification says the same thing.
class LivePill extends StatelessWidget {
  const LivePill({super.key});

  String _label(LanguageController lang, LiveController controller) {
    final peer = controller.peerName;
    return switch (controller.kind) {
      LiveKind.supportUser => lang.t('Support চলছে', 'Support active'),
      LiveKind.supportAdmin => lang.t(
          'Support${peer == null || peer.isEmpty ? '' : ' — $peer'}',
          'Support${peer == null || peer.isEmpty ? '' : ' — $peer'}'),
      LiveKind.demoAdmin => 'Live Demo',
      LiveKind.demoWatch => lang.t('Live Demo দেখছেন', 'Watching Live Demo'),
      LiveKind.groupAdmin => 'Group Call',
      LiveKind.groupUser => 'Group Call',
      LiveKind.call => lang.t(
          'কল${peer == null || peer.isEmpty ? '' : ' — $peer'}',
          'Call${peer == null || peer.isEmpty ? '' : ' — $peer'}'),
      null => '',
    };
  }

  IconData _icon(LiveKind? kind) => switch (kind) {
        LiveKind.supportUser || LiveKind.supportAdmin => Icons.support_agent,
        LiveKind.demoAdmin || LiveKind.demoWatch => Icons.live_tv_outlined,
        LiveKind.groupAdmin || LiveKind.groupUser => Icons.groups_outlined,
        LiveKind.call => Icons.call_outlined,
        null => Icons.circle,
      };

  Future<void> _end(BuildContext context) async {
    final controller = LiveController.instance;
    final isWatchOnly = controller.kind == LiveKind.demoWatch ||
        controller.kind == LiveKind.groupUser;
    final ok = await confirmLiveEnd(
      context,
      titleBn: isWatchOnly ? 'বের হয়ে যাবেন?' : 'লাইভ সেশন শেষ করবেন?',
      titleEn: isWatchOnly ? 'Leave?' : 'End the live session?',
      bodyBn: isWatchOnly
          ? 'আপনি বের হয়ে যাবেন; সেশন অন্যদের জন্য চলতে থাকবে।'
          : 'সেশনটি শেষ হয়ে যাবে।',
      bodyEn: isWatchOnly
          ? 'You will leave; the session continues for others.'
          : 'The session will end.',
    );
    if (ok) await controller.requestEnd();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    return AnimatedBuilder(
      animation: LiveController.instance,
      builder: (context, _) {
        final controller = LiveController.instance;
        if (!controller.isActive) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: controller.reopenBuilder == null
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute(builder: controller.reopenBuilder!)),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.navyCard.withOpacity(0.96),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.green.withOpacity(0.55)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.45),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: controller.isReconnecting
                            ? AppColors.orange
                            : AppColors.green,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Icon(_icon(controller.kind),
                        size: 18, color: AppColors.green),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        controller.isReconnecting
                            ? lang.t('আবার সংযোগ হচ্ছে…', 'Reconnecting…')
                            : _label(lang, controller),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: () => _end(context),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.danger.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                              color: AppColors.danger.withOpacity(0.55)),
                        ),
                        child: Text(
                          lang.t('শেষ করুন', 'End'),
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
