import 'ads_config.dart';
import 'browser_config.dart';
import 'json_num.dart';
import 'home_layout.dart';

class AppNotification {
  final String id;
  final String
      type; // welcome_bonus | new_task | task_approved | task_rejected | referral_bonus | withdrawal_approved | withdrawal_rejected | announcement
  final String title;
  final String body;
  final bool isRead;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.isRead = false,
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? 'announcement',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? json['message']?.toString() ?? '',
        isRead: json['isRead'] == true || json['read'] == true,
        createdAt: json['createdAt'] != null
            ? DateTime.tryParse(json['createdAt'].toString())
            : null,
      );
}

class ReferralInfo {
  final String code;
  final String link;
  final int totalReferrals;
  final double totalBonus;

  const ReferralInfo({
    required this.code,
    required this.link,
    this.totalReferrals = 0,
    this.totalBonus = 0,
  });

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => ReferralInfo(
        code:
            json['code']?.toString() ?? json['referralCode']?.toString() ?? '',
        link:
            json['link']?.toString() ?? json['referralLink']?.toString() ?? '',
        totalReferrals: toIntOrNull(json['totalReferrals']) ?? 0,
        totalBonus: toDoubleOrNull(json['totalBonus']) ??
            toDoubleOrNull(json['totalReferralEarnings']) ??
            0,
      );
}

class AppSettings {
  final double minWithdraw;
  final double welcomeBonus;
  final double referralBonus;

  /// How many approved referrals a user needs before withdrawing.
  final int minReferralsForWithdraw;

  /// Daily login bonus amount (0 = off). The server decides eligibility.
  final double dailyBonus;

  /// Admin-editable content, served by GET /settings. Empty = hidden.
  final String homeBannerText;
  final String appNoticeText;
  final String supportWhatsapp;
  final String supportTelegram;
  final String comingSoonText;

  /// Which task category is live (only 'data_entry' in v1).
  final String activeTaskCategory;

  /// In-app update info (APK-link distribution, no Play Store), served by
  /// GET /settings and editable in the Admin Panel. The update popup shows
  /// when [latestVersionCode] is greater than the installed build's code.
  final int latestVersionCode;
  final String latestVersionName;
  final String updateUrl;
  final String updateMessage;
  final bool forceUpdate;

  /// Home screen layout (section order + visibility) arranged by the owner
  /// in the Admin Panel and served by GET /settings. Empty when the server
  /// sent nothing usable — the Home screen then falls back to the factory
  /// order with every section visible (see HomeLayout.resolve).
  final List<HomeSectionSetting> homeLayout;

  /// Telegram channel-join gate (admin-editable, served by GET /settings).
  /// When enabled, non-admin users must join the channel and pass the
  /// server-side verification before they can enter the app.
  final bool telegramGateEnabled;
  final String telegramChannelUrl;

  /// Active design/theme id (one of the seven built-in designs, see
  /// theme/app_theme.dart AppPalettes). Chosen by the owner in the Admin
  /// Panel and served by GET /settings; applied via ThemeController
  /// whenever settings are fetched, so switching needs no app update.
  final String appTheme;

  /// Active launcher icon id (one of the 22 built-in icons, see
  /// icons/app_icons.dart AppIcons). Chosen by the owner in the Admin
  /// Panel and served by GET /settings; applied via AppIconController
  /// whenever settings are fetched, so switching needs no app update.
  final String appIcon;

  /// Community Feed master switch (Admin Panel), served by GET /settings.
  /// When false the Feed tab is hidden and the server blocks feed APIs.
  final bool feedEnabled;

  /// Max feed posts per user per day (0 = unlimited), admin-editable.
  final int feedMaxPostsPerDay;

  /// Default app language ('en' or 'bn') chosen by the owner in the Admin
  /// Panel, served by GET /settings. Applies only to users who never
  /// picked a language in their own Settings (see LanguageController).
  final String appLanguage;

  /// Adsterra ads config (master switch, per-slot banner codes, sponsored
  /// Direct Link cards, sponsored break), served by GET /settings under
  /// `ads` and edited in the Admin Panel. See models/ads_config.dart.
  final AdsConfig ads;

  /// In-app Browser section (Admin Panel → ব্রাউজার সেকশন).
  final BrowserConfig browser;

  const AppSettings({
    this.minWithdraw = 200,
    this.welcomeBonus = 50,
    this.referralBonus = 20,
    this.minReferralsForWithdraw = 3,
    this.dailyBonus = 0,
    this.homeBannerText = '',
    this.appNoticeText = '',
    this.supportWhatsapp = '',
    this.supportTelegram = '',
    this.comingSoonText = 'শীঘ্রই আসছে',
    this.activeTaskCategory = 'data_entry',
    this.latestVersionCode = 0,
    this.latestVersionName = '',
    this.updateUrl = '',
    this.updateMessage =
        'নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।',
    this.forceUpdate = false,
    this.homeLayout = const [],
    this.telegramGateEnabled = true,
    this.telegramChannelUrl = 'https://t.me/dataentrywork640',
    this.appTheme = 'midnight_neon',
    this.appIcon = 'default',
    this.feedEnabled = true,
    this.feedMaxPostsPerDay = 5,
    this.appLanguage = 'en',
    this.ads = const AdsConfig(),
    this.browser = const BrowserConfig(),
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    // Accept both the flat payload and a { settings: {...} } envelope.
    final Map<String, dynamic> j = (json['settings'] is Map)
        ? (json['settings'] as Map).cast<String, dynamic>()
        : json;
    // Camel-case keys arrive in taka from GET /settings; the *_paisa
    // snake-case keys (admin/raw settings shape) arrive in paisa.
    double money(String camel, String snakePaisa, double fallback) =>
        toDoubleOrNull(j[camel]) ??
        (toDoubleOrNull(j[snakePaisa]) != null
            ? (toDoubleOrNull(j[snakePaisa]) ?? 0) / 100
            : fallback);
    String text(String camel, String snake, String fallback) =>
        j[camel]?.toString() ?? j[snake]?.toString() ?? fallback;
    return AppSettings(
      minWithdraw: money('minWithdraw', 'min_withdraw_paisa', 200),
      welcomeBonus: money('welcomeBonus', 'welcome_bonus_paisa', 50),
      referralBonus: money('referralBonus', 'referral_bonus_paisa', 20),
      minReferralsForWithdraw: toIntOrNull(j['minReferralsForWithdraw']) ??
          toIntOrNull(j['min_referrals_for_withdraw']) ??
          3,
      dailyBonus: toDoubleOrNull(j['dailyBonus']) ??
          (toDoubleOrNull(j['daily_bonus_paisa']) != null
              ? (toDoubleOrNull(j['daily_bonus_paisa']) ?? 0) / 100
              : 0),
      homeBannerText: text('homeBannerText', 'home_banner_text', ''),
      appNoticeText: text('appNoticeText', 'app_notice_text', ''),
      supportWhatsapp: text('supportWhatsapp', 'support_whatsapp', ''),
      supportTelegram: text('supportTelegram', 'support_telegram', ''),
      comingSoonText: text('comingSoonText', 'coming_soon_text', 'শীঘ্রই আসছে'),
      activeTaskCategory:
          text('activeTaskCategory', 'active_task_category', 'data_entry'),
      latestVersionCode: toIntOrNull(j['latestVersionCode']) ??
          toIntOrNull(j['latest_version_code']) ??
          0,
      latestVersionName: text('latestVersionName', 'latest_version_name', ''),
      updateUrl: text('updateUrl', 'update_url', ''),
      updateMessage: text('updateMessage', 'update_message',
          'নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।'),
      forceUpdate: j['forceUpdate'] == true ||
          j['force_update'] == true ||
          j['forceUpdate']?.toString() == 'true' ||
          j['force_update']?.toString() == 'true',
      homeLayout: HomeLayout.parse(j['homeLayout'] ?? j['home_layout']),
      telegramGateEnabled: j['telegramGateEnabled'] == true ||
          j['telegram_gate_enabled'] == true ||
          j['telegramGateEnabled']?.toString() == 'true' ||
          j['telegram_gate_enabled']?.toString() == 'true',
      telegramChannelUrl: text('telegramChannelUrl', 'telegram_channel_url',
          'https://t.me/dataentrywork640'),
      appTheme: text('appTheme', 'app_theme', 'midnight_neon'),
      appIcon: text('appIcon', 'app_icon', 'default'),
      // Absent key (older server) = feed on, matching the server default.
      feedEnabled: j['feedEnabled'] != false &&
          j['feed_enabled'] != false &&
          j['feedEnabled']?.toString() != 'false' &&
          j['feed_enabled']?.toString() != 'false',
      feedMaxPostsPerDay: toIntOrNull(j['feedMaxPostsPerDay']) ??
          toIntOrNull(j['feed_max_posts_per_day']) ??
          5,
      appLanguage:
          text('appLanguage', 'app_language', 'en') == 'bn' ? 'bn' : 'en',
      ads: AdsConfig.fromJson(j['ads']),
      browser: j['browser'] is Map
          ? BrowserConfig.fromJson(j['browser'])
          : BrowserConfig(
              enabled: j['browser_enabled'] == true ||
                  j['browser_enabled']?.toString() == 'true',
              url: j['browser_url']?.toString() ?? '',
              title: j['browser_title']?.toString() ?? '',
            ),
    );
  }
}
