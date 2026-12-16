'use strict';
const express = require('express');
const { getSetting } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { toTaka, asyncRoute } = require('../utils');
const { normalizeHomeLayout, DEFAULT_HOME_LAYOUT } = require('../home-layout');

const router = express.Router();

// The app ships with seven built-in designs; the owner picks one in the
// Admin Panel and it is served to every app as `appTheme` (no app update
// needed to switch). Keep this list in sync with AppPalettes in the app.
const APP_THEME_IDS = ['midnight_neon', 'royal_gold', 'emerald', 'sunset_red', 'pink_candy', 'ocean_cyan', 'violet_royal'];
const DEFAULT_APP_THEME = 'midnight_neon';

// The app ships with 22 built-in launcher icons (default + 11 owner
// designs + 10 ready-made); the owner picks one in the Admin Panel and
// it is served to every app as `appIcon` (no app update needed to
// switch). Keep this list in sync with AppIcons in the app.
const APP_ICON_IDS = ['default', 'u_worksmart', 'u_socialpen', 'u_phonesocial', 'u_goldend', 'u_robotposter', 'u_premiumgold', 'u_bluepro', 'u_varsitypro', 'u_phonepro', 'u_crownphone', 'u_robotphone', 'm_crownd', 'm_socialring', 'm_robot', 'm_laptopd', 'm_violetroyal', 'm_emerald', 'm_sunsetred', 'm_pinkcandy', 'm_goldcoins', 'm_homeworkbook'];
const DEFAULT_APP_ICON = 'default';

// ---------------------------------------------------------------------------
// GET /api/settings — public (any logged-in user) app settings.
//
// Returns ONLY user-safe values, in taka / plain text, so the app can show
// admin-editable amounts and content without an app update. NEVER add
// telegram_bot_token, telegram_chat_id or any other secret here — those are
// server-side only (see services/telegram.js and routes/admin.js).
// ---------------------------------------------------------------------------
router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const [minWithdrawPaisa, welcomePaisa, referralPaisa, minRefs, dailyPaisa,
    homeBanner, notice, supportWhatsapp, supportTelegram, comingSoon,
    activeCategory, latestVersionCode, latestVersionName, updateUrl,
    updateMessage, forceUpdate, homeLayoutRaw,
    telegramGateEnabled, telegramChannelUrl, appThemeRaw, appIconRaw,
    adsEnabled, adBannerHome, adBannerHome2, adBannerTasks, adBannerTaskDetails,
    adBannerWallet, adBannerWithdraw, adBannerProfile, adBannerFeed,
    adDirect1Title, adDirect1Url, adDirect2Title, adDirect2Url,
    adDirect3Title, adDirect3Url,
    adBreakEnabled, adBreakUrl, adBreakMaxPerDay,
    adSectionHome, adSectionHome2, adSectionTasks, adSectionTaskDetails,
    adSectionWallet, adSectionWithdraw, adSectionProfile, adSectionFeed,
    adDailyLimit,
    browserEnabled, browserUrl, browserTitle,
    feedEnabled, feedMaxPostsPerDay, appLanguageRaw] = await Promise.all([
    getSetting(null, 'min_withdraw_paisa', 20000),
    getSetting(null, 'welcome_bonus_paisa', 5000),
    getSetting(null, 'referral_bonus_paisa', 2000),
    getSetting(null, 'min_referrals_for_withdraw', 3),
    getSetting(null, 'daily_bonus_paisa', 0),
    getSetting(null, 'home_banner_text', ''),
    getSetting(null, 'app_notice_text', ''),
    getSetting(null, 'support_whatsapp', ''),
    getSetting(null, 'support_telegram', ''),
    getSetting(null, 'coming_soon_text', 'শীঘ্রই আসছে'),
    getSetting(null, 'active_task_category', 'data_entry'),
    // In-app update (APK-link distribution, no Play Store): the app compares
    // latestVersionCode with its own version code and, when newer, offers an
    // in-app download of updateUrl. All five values are admin-editable.
    getSetting(null, 'latest_version_code', 2),
    getSetting(null, 'latest_version_name', '1.1.0'),
    getSetting(null, 'update_url', 'https://github.com/apurboislamsiyam640-byte/cart3r/releases/latest/download/CART3R.apk'),
    getSetting(null, 'update_message', 'নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।'),
    getSetting(null, 'force_update', false),
    // Home screen layout (section order + visibility) set from the Admin
    // Panel; normalized below so the app always gets a complete, valid list.
    getSetting(null, 'home_layout', DEFAULT_HOME_LAYOUT),
    // Telegram channel-join gate: only the on/off flag and the public
    // channel link are user-safe. The bot token, chat id and webhook
    // secret must NEVER be added here.
    getSetting(null, 'telegram_gate_enabled', true),
    getSetting(null, 'telegram_channel_url', 'https://t.me/dataentrywork640'),
    // Active app design (theme id). Admin-editable; unknown values fall
    // back to the default design so the app always gets a valid id.
    getSetting(null, 'app_theme', DEFAULT_APP_THEME),
    // Active launcher icon id. Admin-editable; unknown values fall back
    // to the default icon so the app always gets a valid id.
    getSetting(null, 'app_icon', DEFAULT_APP_ICON),
    // Adsterra ads (owner pastes his codes/links in the Admin Panel). The
    // codes are the owner's PUBLIC ad snippets — they are meant to be
    // rendered on users' phones, so serving them here is by design; they
    // are not secrets. The app decides what to render (master switch etc.).
    getSetting(null, 'ads_enabled', false),
    getSetting(null, 'ad_banner_home_code', ''),
    getSetting(null, 'ad_banner_home2_code', ''),
    getSetting(null, 'ad_banner_tasks_code', ''),
    getSetting(null, 'ad_banner_task_details_code', ''),
    getSetting(null, 'ad_banner_wallet_code', ''),
    getSetting(null, 'ad_banner_withdraw_code', ''),
    getSetting(null, 'ad_banner_profile_code', ''),
    getSetting(null, 'ad_banner_feed_code', ''),
    getSetting(null, 'ad_direct_1_title', ''),
    getSetting(null, 'ad_direct_1_url', ''),
    getSetting(null, 'ad_direct_2_title', ''),
    getSetting(null, 'ad_direct_2_url', ''),
    getSetting(null, 'ad_direct_3_title', ''),
    getSetting(null, 'ad_direct_3_url', ''),
    getSetting(null, 'ad_break_enabled', false),
    getSetting(null, 'ad_break_url', ''),
    getSetting(null, 'ad_break_max_per_day', 1),
    // Per-slot ad section switches (default ON; only an explicit false
    // turns a slot off) + per-user daily ad cap (0 = unlimited).
    getSetting(null, 'ad_section_home_enabled', true),
    getSetting(null, 'ad_section_home2_enabled', true),
    getSetting(null, 'ad_section_tasks_enabled', true),
    getSetting(null, 'ad_section_task_details_enabled', true),
    getSetting(null, 'ad_section_wallet_enabled', true),
    getSetting(null, 'ad_section_withdraw_enabled', true),
    getSetting(null, 'ad_section_profile_enabled', true),
    getSetting(null, 'ad_section_feed_enabled', true),
    getSetting(null, 'ad_daily_limit', 0),
    // Browser section (Admin Panel): in-app WebView to an owner-set
    // work website. Public values only — no credentials ever stored.
    getSetting(null, 'browser_enabled', false),
    getSetting(null, 'browser_url', ''),
    getSetting(null, 'browser_title', ''),
    // Community Feed master switch + daily post limit (Admin Panel).
    // feedEnabled=false hides the Feed tab in the app and blocks the
    // feed APIs server-side; 0 max posts = unlimited.
    getSetting(null, 'feed_enabled', true),
    getSetting(null, 'feed_max_posts_per_day', 5),
    // Default app language for users who never picked one in Settings.
    getSetting(null, 'app_language', 'en'),
  ]);
  // Direct Links become sponsored cards on Home; only entries with a real
  // URL are sent (an empty title falls back to a generic label in the app).
  const directLinks = [
    { title: String(adDirect1Title || ''), url: String(adDirect1Url || '') },
    { title: String(adDirect2Title || ''), url: String(adDirect2Url || '') },
    { title: String(adDirect3Title || ''), url: String(adDirect3Url || '') },
  ].filter((l) => l.url.trim() !== '');
  const breakMax = Number(adBreakMaxPerDay);
  // Section switches default ON: anything but an explicit false/'false'
  // (including a missing key on an older DB) means the slot shows.
  const sectionEnabled = (v) => !(v === false || v === 'false');
  const dailyLimitNum = Number(adDailyLimit);
  res.json({
    minWithdraw: toTaka(minWithdrawPaisa),
    welcomeBonus: toTaka(welcomePaisa),
    referralBonus: toTaka(referralPaisa),
    minReferralsForWithdraw: Number(minRefs) || 0,
    dailyBonus: toTaka(dailyPaisa),
    homeBannerText: String(homeBanner || ''),
    appNoticeText: String(notice || ''),
    supportWhatsapp: '', // personal number no longer shown in app
    supportTelegram: String(supportTelegram || ''),
    comingSoonText: String(comingSoon || ''),
    activeTaskCategory: String(activeCategory || 'data_entry'),
    latestVersionCode: Number(latestVersionCode) || 0,
    latestVersionName: String(latestVersionName || ''),
    updateUrl: String(updateUrl || ''),
    updateMessage: String(updateMessage || ''),
    forceUpdate: forceUpdate === true || forceUpdate === 'true',
    homeLayout: normalizeHomeLayout(homeLayoutRaw) || DEFAULT_HOME_LAYOUT,
    telegramGateEnabled: telegramGateEnabled === true || telegramGateEnabled === 'true',
    telegramChannelUrl: String(telegramChannelUrl || 'https://t.me/dataentrywork640'),
    appTheme: APP_THEME_IDS.includes(appThemeRaw) ? appThemeRaw : DEFAULT_APP_THEME,
    appIcon: APP_ICON_IDS.includes(appIconRaw) ? appIconRaw : DEFAULT_APP_ICON,
    feedEnabled: feedEnabled === true || feedEnabled === 'true',
    feedMaxPostsPerDay: Number.isFinite(Number(feedMaxPostsPerDay))
      ? Math.max(0, Math.trunc(Number(feedMaxPostsPerDay))) : 5,
    appLanguage: appLanguageRaw === 'bn' ? 'bn' : 'en',
    browser: {
      enabled: browserEnabled === true || browserEnabled === 'true',
      url: String(browserUrl || ''),
      title: String(browserTitle || ''),
    },
    // Ads config exactly as stored; the app applies the master switch and
    // per-slot emptiness rules. See models/ads_config.dart in the app.
    ads: {
      enabled: adsEnabled === true || adsEnabled === 'true',
      banners: {
        home: String(adBannerHome || ''),
        home2: String(adBannerHome2 || ''),
        tasks: String(adBannerTasks || ''),
        task_details: String(adBannerTaskDetails || ''),
        wallet: String(adBannerWallet || ''),
        withdraw: String(adBannerWithdraw || ''),
        profile: String(adBannerProfile || ''),
        feed: String(adBannerFeed || ''),
      },
      // Per-slot on/off (Admin Panel); a false slot hides its banner
      // even when a code is pasted. dailyLimit caps ads per user per
      // day in the app (0 = unlimited).
      sections: {
        home: sectionEnabled(adSectionHome),
        home2: sectionEnabled(adSectionHome2),
        tasks: sectionEnabled(adSectionTasks),
        task_details: sectionEnabled(adSectionTaskDetails),
        wallet: sectionEnabled(adSectionWallet),
        withdraw: sectionEnabled(adSectionWithdraw),
        profile: sectionEnabled(adSectionProfile),
        feed: sectionEnabled(adSectionFeed),
      },
      dailyLimit: Number.isFinite(dailyLimitNum)
        ? Math.min(100000, Math.max(0, Math.trunc(dailyLimitNum))) : 0,
      directLinks,
      breakAd: {
        enabled: adBreakEnabled === true || adBreakEnabled === 'true',
        url: String(adBreakUrl || ''),
        maxPerDay: Number.isFinite(breakMax) ? Math.trunc(breakMax) : 1,
      },
    },
  });
}));

module.exports = router;
