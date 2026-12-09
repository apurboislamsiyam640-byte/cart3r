import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../l10n/app_strings.dart';
import '../models/app_notification.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Invite & Earn: referral code copy + share (WhatsApp / Facebook /
/// Messenger / any app via the system share sheet) and referral stats.
/// The referral owner earns ৳20 per valid signup — credited server-side,
/// once, with self-referral and duplicate-device abuse blocked server-side.
class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key});

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  ReferralInfo? _info;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final info = await context.read<ApiService>().referralInfo();
      if (mounted) {
        setState(() {
          _info = info;
          _loading = false;
        });
      }
    } catch (_) {
      // Fall back to the signed-in user's own referral code.
      final user = context.read<AuthProvider>().user;
      if (mounted && user != null) {
        setState(() {
          _info = ReferralInfo(
            code: user.referralCode,
            link:
                '${AppConfig.publicBaseUrl}/register?ref=${user.referralCode}',
          );
          _loading = false;
        });
      }
    }
  }

  String get _link {
    final info = _info;
    if (info != null && info.link.isNotEmpty) return info.link;
    return '${AppConfig.publicBaseUrl}/register?ref=${_info?.code ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageController>();
    final code = _info?.code ?? '';
    return GradientScaffold(
      appBar: AppBar(title: Text(lang.t('ইনভাইট ও আয়', 'Invite & Earn'))),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GlassCard(
                    gradient: AppColors.balanceGradient,
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(Icons.redeem,
                            size: 52, color: Color(0xFFFFC93C)),
                        const SizedBox(height: 10),
                        Text(
                            lang.t('বন্ধুদের ইনভাইট করুন\nআরও বেশি আয় করুন!',
                                'Invite your friends\nand earn more!'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 8),
                        Text(
                          lang.t(
                              'প্রতিটি সফল রেফারেলে ${formatTaka(AppConfig.referralBonus)} বোনাস পান',
                              'Earn a ${formatTaka(AppConfig.referralBonus)} bonus for every successful referral'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(lang.t('আপনার রেফারেল কোড', 'Your Referral Code'),
                      style: const TextStyle(color: AppColors.textMuted)),
                  const SizedBox(height: 8),
                  GlassCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(code,
                              style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2)),
                        ),
                        IconButton(
                          icon: Icon(Icons.copy,
                              color: AppColors.electricBlue),
                          onPressed: () async {
                            await Clipboard.setData(
                                ClipboardData(text: code));
                            if (context.mounted) {
                              showMessage(
                                  context,
                                  lang.t('রেফারেল কোড কপি হয়েছে।',
                                      'Referral code copied.'));
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(_link,
                      style: const TextStyle(
                          color: AppColors.textMuted, fontSize: 12.5)),
                  const SizedBox(height: 16),
                  GradientButton(
                    label: lang.t('এখনই শেয়ার করুন', 'Share Now'),
                    icon: Icons.share,
                    onPressed: () => Share.share(
                      lang.t(
                          'Data entry Homework-এ যোগ দিন! ডাটা এন্ট্রি টাস্ক সম্পন্ন করে আয় করুন। আমার রেফারেল লিংক: $_link',
                          'Join Data entry Homework and earn by completing data entry tasks. My referral link: $_link'),
                      subject: 'Data entry Homework Invite',
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(lang.t('রেফারেল পরিসংখ্যান', 'Referral Statistics'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: GlassCard(
                          child: Column(
                            children: [
                              Icon(Icons.group,
                                  color: AppColors.electricBlue),
                              const SizedBox(height: 8),
                              Text('${_info?.totalReferrals ?? 0}',
                                  style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800)),
                              Text(lang.t('মোট রেফারেল', 'Total Referrals'),
                                  style: const TextStyle(
                                      color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GlassCard(
                          child: Column(
                            children: [
                              const Icon(Icons.monetization_on,
                                  color: Color(0xFFFFC93C)),
                              const SizedBox(height: 8),
                              Text(formatTaka(_info?.totalBonus ?? 0),
                                  style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w800)),
                              Text(lang.t('মোট বোনাস', 'Total Bonus'),
                                  style: const TextStyle(
                                      color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  GlassCard(
                    child: Row(
                      children: [
                        const Icon(Icons.emoji_events,
                            color: Color(0xFFFFC93C)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(lang.t('যত বেশি রেফার করবেন, আয় তত বেশি!',
                              'The more you refer, the more you earn!')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
