'use strict';
const { pool, getSetting } = require('../db');
const config = require('../config');

/**
 * Server-side Telegram admin alerts.
 * The bot token + chat id live ONLY on the server (app_settings, set by an
 * admin, or env vars). They are never returned to the mobile app, except a
 * masked "is configured" flag on the admin-only settings endpoint.
 */
async function getTelegramConfig() {
  let token = config.telegramBotTokenEnv;
  let chatId = config.telegramChatIdEnv;
  try {
    if (!token) token = await getSetting(null, 'telegram_bot_token', '');
    if (!chatId) chatId = await getSetting(null, 'telegram_chat_id', '');
  } catch (_) { /* DB not ready — alerts are best-effort */ }
  return { token: token || '', chatId: chatId || '' };
}

async function notifyAdmin(text) {
  try {
    const { token, chatId } = await getTelegramConfig();
    if (!token || !chatId) return false; // not configured — silently skip
    const res = await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ chat_id: chatId, text, parse_mode: 'HTML' }),
    });
    if (!res.ok) console.error('[telegram] send failed', res.status);
    return res.ok;
  } catch (err) {
    console.error('[telegram] error', err.message);
    return false; // never break the main request because an alert failed
  }
}

const events = {
  newRegistration: (u) => `🆕 <b>CART3R new registration</b>\nName: ${u.full_name}\nGmail: ${u.gmail}\nWhatsApp: ${u.whatsapp_number}`,
  withdrawRequest: (w) => `💸 <b>Withdraw request</b>\nAmount: ৳${Number(w.amount_paisa) / 100}\nMethod: ${w.method}\nAccount: ${w.account_number}\nRef: ${w.transaction_ref}`,
  taskSubmission: (s) => `📝 <b>Task submitted</b>\nTask: ${s.task_id}\nUser: ${s.user_id}`,
  suspiciousLogin: (u, ip) => `⚠️ <b>Suspicious login</b>\nAccount: ${u.gmail}\nFailed attempts reached the limit; account temporarily locked.\nIP: ${ip || 'unknown'}`,
  referralFlagged: (r) => `🚩 <b>Referral needs review</b>\nReferral: ${r.id}\nReason: same app instance id as an existing account (advisory only).`,
};

module.exports = { notifyAdmin, events, getTelegramConfig, pool };
