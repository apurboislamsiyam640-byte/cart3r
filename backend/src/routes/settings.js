'use strict';
const express = require('express');
const { getSetting } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { toTaka, asyncRoute } = require('../utils');

const router = express.Router();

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
    activeCategory] = await Promise.all([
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
  ]);
  res.json({
    minWithdraw: toTaka(minWithdrawPaisa),
    welcomeBonus: toTaka(welcomePaisa),
    referralBonus: toTaka(referralPaisa),
    minReferralsForWithdraw: Number(minRefs) || 0,
    dailyBonus: toTaka(dailyPaisa),
    homeBannerText: String(homeBanner || ''),
    appNoticeText: String(notice || ''),
    supportWhatsapp: String(supportWhatsapp || ''),
    supportTelegram: String(supportTelegram || ''),
    comingSoonText: String(comingSoon || ''),
    activeTaskCategory: String(activeCategory || 'data_entry'),
  });
}));

module.exports = router;
