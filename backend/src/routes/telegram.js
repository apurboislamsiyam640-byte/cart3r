'use strict';
const express = require('express');
const crypto = require('crypto');
const { pool, getSetting } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const telegram = require('../services/telegram');

const DEFAULT_CHANNEL_USERNAME = 'dataentrywork640';
const DEFAULT_CHANNEL_URL = 'https://t.me/dataentrywork640';
const DEFAULT_BOT_USERNAME = 'Otphaker_bot';

/** Gate-related settings with their factory defaults (admin-editable). */
async function gateSettings() {
  const [channelUsername, channelUrl, botUsername] = await Promise.all([
    getSetting(null, 'telegram_channel_username', DEFAULT_CHANNEL_USERNAME),
    getSetting(null, 'telegram_channel_url', DEFAULT_CHANNEL_URL),
    getSetting(null, 'telegram_bot_username', DEFAULT_BOT_USERNAME),
  ]);
  return {
    channelUsername: String(channelUsername || DEFAULT_CHANNEL_USERNAME).replace(/^@/, ''),
    channelUrl: String(channelUrl || DEFAULT_CHANNEL_URL),
    botUsername: String(botUsername || DEFAULT_BOT_USERNAME).replace(/^@/, ''),
  };
}

const router = express.Router();

// ------------------------------------------------------------- webhook
// Telegram calls this when a user messages the bot. The only update we act
// on is "/start <code>": the code is the personal deep-link code issued by
// GET /telegram/status, and matching it links the sender's Telegram account
// (message.from.id) to their app account. The bot then walks the user into
// the channel with an inline button — the app gate screen stays minimal.
// Requests are authenticated with the secret Telegram echoes in the
// X-Telegram-Bot-Api-Secret-Token header (set by setup-webhook below).
// We ALWAYS answer 200 {} — a non-200 would make Telegram retry for days.
async function handleUpdate(update) {
  const msg = update && update.message;
  if (!msg || !msg.from || !msg.chat) return;
  const text = String(msg.text || '').trim();
  if (!text.startsWith('/start')) return;

  const { channelUrl } = await gateSettings();
  const replyMarkup = {
    inline_keyboard: [[{ text: '📢 চ্যানেলে জয়েন করুন', url: channelUrl }]],
  };
  const code = text.split(/\s+/)[1];

  if (code) {
    const { rows } = await pool.query(
      'SELECT id FROM users WHERE telegram_link_code=$1', [code]
    );
    if (rows.length) {
      // One Telegram account per app account: free this Telegram id from
      // any other account first, then link it here and burn the code.
      await pool.query(
        'UPDATE users SET telegram_user_id=NULL, updated_at=now() WHERE telegram_user_id=$1 AND id<>$2',
        [msg.from.id, rows[0].id]
      );
      await pool.query(
        'UPDATE users SET telegram_user_id=$2, telegram_link_code=NULL, updated_at=now() WHERE id=$1',
        [rows[0].id, msg.from.id]
      );
      await telegram.apiCall('sendMessage', {
        chat_id: msg.chat.id,
        text: '✅ আপনার Telegram যুক্ত হয়েছে!\nপ্রথমে চ্যানেলে জয়েন করুন, তারপর অ্যাপে ফিরে \'ভেরিফাই\' চাপুন।',
        reply_markup: replyMarkup,
      });
      return;
    }
  }
  // Plain /start (or a stale code): still walk them into the channel.
  await telegram.apiCall('sendMessage', {
    chat_id: msg.chat.id,
    text: 'প্রথমে চ্যানেলে জয়েন করুন, তারপর অ্যাপে ফিরে \'ভেরিফাই\' চাপুন।',
    reply_markup: replyMarkup,
  });
}

router.post('/webhook', async (req, res) => {
  try {
    const secret = await telegram.getWebhookSecret();
    if (req.headers['x-telegram-bot-api-secret-token'] === secret) {
      await handleUpdate(req.body || {});
    }
  } catch (err) {
    console.error('[telegram] webhook error', err.message);
  }
  res.json({});
});

// -------------------------------------------------------------- status
// GET /api/telegram/status — the gate screen's state. Issues (once) the
// personal link code the bot's /start deep link carries. botStartUrl is
// only sent while the account is not linked yet.
router.get('/status', requireAuth, asyncRoute(async (req, res) => {
  const user = req.user;
  const { channelUrl, botUsername } = await gateSettings();
  let code = user.telegram_link_code;
  if (!user.telegram_user_id && !code) {
    code = crypto.randomBytes(5).toString('hex'); // 10 hex chars
    await pool.query(
      'UPDATE users SET telegram_link_code=$2, updated_at=now() WHERE id=$1',
      [user.id, code]
    );
  }
  const linked = Boolean(user.telegram_user_id);
  res.json({
    linked,
    joined: Boolean(user.telegram_joined_at),
    channelUrl,
    botUsername,
    botStartUrl: linked ? null : `https://t.me/${botUsername}?start=${code}`,
  });
}));

// -------------------------------------------------------------- verify
// POST /api/telegram/verify — asks Telegram (getChatMember) whether the
// linked Telegram account is in the channel. EVERY outcome is HTTP 200
// with { joined, reason? } — the app branches on `reason`, so failures are
// data, not exceptions. joined is only ever set here, server-side.
router.post('/verify', requireAuth, asyncRoute(async (req, res) => {
  const user = req.user;
  if (!user.telegram_user_id) {
    return res.json({ joined: false, reason: 'not_linked' });
  }
  const { token } = await telegram.getTelegramConfig();
  if (!token) {
    return res.json({ joined: false, reason: 'bot_not_configured' });
  }
  const { channelUsername } = await gateSettings();
  let member;
  try {
    member = await telegram.apiCall('getChatMember', {
      chat_id: `@${channelUsername}`,
      user_id: Number(user.telegram_user_id),
    });
  } catch (err) {
    const desc = String((err && err.telegramDescription) || (err && err.message) || '');
    // The bot cannot see the channel at all: it is not a member/admin of
    // it, or the channel username is wrong. Membership cannot be checked
    // until the owner fixes that — distinct from the user not joining.
    if (/chat not found|bot is not a member|not a member of|not enough rights|administrator rights|member list is inaccessible/i.test(desc)) {
      return res.json({ joined: false, reason: 'bot_not_admin' });
    }
    return res.json({ joined: false, reason: 'error' });
  }
  const isMember = member && (
    member.status === 'creator' ||
    member.status === 'administrator' ||
    member.status === 'member' ||
    (member.status === 'restricted' && member.is_member === true)
  );
  if (!isMember) {
    return res.json({ joined: false, reason: 'not_member' });
  }
  await pool.query(
    'UPDATE users SET telegram_joined_at=now(), updated_at=now() WHERE id=$1',
    [user.id]
  );
  res.json({ joined: true });
}));

// ------------------------------------------------- admin: webhook setup
// POST /api/admin/telegram/setup-webhook — the owner presses this in the
// Admin Panel AFTER saving the bot token. Points Telegram's webhook at
// this server with the stored secret, so /start linking starts working.
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

adminRouter.post('/setup-webhook', asyncRoute(async (req, res) => {
  const { token } = await telegram.getTelegramConfig();
  if (!token) throw fail(400, 'Telegram bot token is not configured on the server yet');
  const secret = await telegram.getWebhookSecret();
  const base = (process.env.PUBLIC_BASE_URL || 'https://cart3r-three.vercel.app').replace(/\/$/, '');
  const webhookUrl = `${base}/api/telegram/webhook`;
  const result = await telegram.apiCall('setWebhook', {
    url: webhookUrl,
    secret_token: secret,
    allowed_updates: ['message'],
  });
  await audit(pool, req.user.id, 'admin.telegram_webhook_setup', 'app_settings', null, req.ip, {});
  res.json({ ok: true, webhookUrl, telegram: result });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
