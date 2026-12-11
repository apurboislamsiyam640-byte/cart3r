'use strict';
const crypto = require('crypto');
const { pool, getSetting, setSetting } = require('../db');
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
      signal: AbortSignal.timeout(10000),
    });
    if (!res.ok) console.error('[telegram] send failed', res.status);
    return res.ok;
  } catch (err) {
    console.error('[telegram] error', err.message);
    return false; // never break the main request because an alert failed
  }
}

/**
 * Generic Telegram Bot API caller. Uses the SAME token source as the admin
 * alerts (env var first, then the server-side app_settings value). Returns
 * Telegram's `result` on success; on failure throws an Error whose
 * `telegramDescription` carries Telegram's own error description so callers
 * can branch on it (e.g. "chat not found" -> the bot is not in the channel).
 * The token is only ever placed in the request URL to api.telegram.org —
 * it is never logged and never returned to any client.
 */
async function apiCall(method, params = {}) {
  const { token } = await getTelegramConfig();
  if (!token) {
    const err = new Error('Telegram bot token is not configured');
    err.telegramDescription = 'bot_not_configured';
    throw err;
  }
  const res = await fetch(`https://api.telegram.org/bot${token}/${method}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(params),
  });
  const data = await res.json().catch(() => null);
  if (!data || data.ok !== true) {
    const description = (data && data.description) || `Telegram API error (HTTP ${res.status})`;
    const err = new Error(description);
    err.telegramDescription = description;
    throw err;
  }
  return data.result;
}

/**
 * The webhook secret Telegram sends back in the
 * X-Telegram-Bot-Api-Secret-Token header. Stored in app_settings (server
 * only, masked in every API response); generated once on first use.
 */
async function getWebhookSecret() {
  let secret = await getSetting(null, 'telegram_webhook_secret', '');
  if (!secret) {
    secret = crypto.randomBytes(24).toString('hex');
    await setSetting(null, 'telegram_webhook_secret', secret, null);
  }
  return String(secret);
}

const events = {
  newRegistration: (u) => `🆕 <b>CART3R new registration</b>\nName: ${u.full_name}\nGmail: ${u.gmail}\nWhatsApp: ${u.whatsapp_number}`,
  withdrawRequest: (w) => `💸 <b>Withdraw request</b>\nAmount: ৳${Number(w.amount_paisa) / 100}\nMethod: ${w.method}\nAccount: ${w.account_number}\nRef: ${w.transaction_ref}`,
  taskSubmission: (s) => `📝 <b>Task submitted</b>\nTask: ${s.task_id}\nUser: ${s.user_id}`,
  suspiciousLogin: (u, ip) => `⚠️ <b>Suspicious login</b>\nAccount: ${u.gmail}\nFailed attempts reached the limit; account temporarily locked.\nIP: ${ip || 'unknown'}`,
  referralFlagged: (r) => `🚩 <b>Referral needs review</b>\nReferral: ${r.id}\nReason: same app instance id as an existing account (advisory only).`,
};

module.exports = { notifyAdmin, events, getTelegramConfig, apiCall, getWebhookSecret, pool };
