'use strict';
const crypto = require('crypto');

/** Taka (number, from the API) -> integer paisa. Throws on bad input. */
function toPaisa(taka) {
  const n = Number(taka);
  if (!Number.isFinite(n) || n < 0) throw Object.assign(new Error('Invalid amount'), { status: 400 });
  return Math.round(n * 100);
}
/** Integer paisa -> taka number for API responses. */
function toTaka(paisa) { return Number(paisa || 0) / 100; }

function txRef(prefix = 'TX') { return `${prefix}-${crypto.randomUUID()}`; }
function referralCodeFor() { return 'CART3R' + crypto.randomBytes(4).toString('hex').toUpperCase(); }
function sha256(s) { return crypto.createHash('sha256').update(String(s)).digest('hex'); }

function fail(status, message) { return Object.assign(new Error(message), { status }); }

function requireFields(body, fields) {
  for (const f of fields) {
    if (body[f] === undefined || body[f] === null || String(body[f]).trim() === '') {
      throw fail(400, `Missing required field: ${f}`);
    }
  }
}
function isEmail(s) { return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(String(s || '')); }
function pageParams(req) {
  const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 20, 1), 100);
  const offset = Math.max(parseInt(req.query.offset, 10) || 0, 0);
  return { limit, offset };
}

async function audit(client, actorUserId, action, entityType, entityId, ip, metadata = {}) {
  await client.query(
    'INSERT INTO audit_logs(actor_user_id, action, entity_type, entity_id, ip, metadata) VALUES ($1,$2,$3,$4,$5,$6)',
    [actorUserId || null, action, entityType || null, entityId ? String(entityId) : null, ip || null, JSON.stringify(metadata)]
  );
}

function walletView(w) {
  if (!w) return null;
  const view = {
    available_balance: toTaka(w.available_paisa),
    pending_balance: toTaka(w.pending_paisa),
    total_balance: toTaka(Number(w.available_paisa) + Number(w.pending_paisa)),
    welcome_bonus: toTaka(w.welcome_bonus_paisa),
    task_earnings: toTaka(w.task_earnings_paisa),
    referral_earnings: toTaka(w.referral_earnings_paisa),
    total_withdrawn: toTaka(w.total_withdrawn_paisa),
  };
  // camelCase aliases: the Flutter app's Wallet.fromJson parses these keys.
  view.availableBalance = view.available_balance;
  view.pendingBalance = view.pending_balance;
  view.totalBalance = view.total_balance;
  view.balance = view.total_balance;
  view.welcomeBonus = view.welcome_bonus;
  view.taskEarnings = view.task_earnings;
  view.referralEarnings = view.referral_earnings;
  view.totalWithdrawn = view.total_withdrawn;
  return view;
}
function userView(u) {
  if (!u) return null;
  // The Flutter app's AppUser model has a single suspended state:
  // isSuspended == (status == 'suspended'). The DB distinguishes 'banned'
  // (hard ban) from 'suspended', so `status` carries the app-facing value
  // and the raw DB value stays available as `account_status`.
  const appStatus = u.status === 'banned' ? 'suspended' : u.status;
  return {
    id: u.id, full_name: u.full_name, gmail: u.gmail, whatsapp_number: u.whatsapp_number,
    role: u.role, status: appStatus, account_status: u.status, is_verified: u.is_verified,
    referral_code: u.referral_code, referred_by_user_id: u.referred_by_user_id,
    last_login_at: u.last_login_at, created_at: u.created_at,
    // user_no: permanent sequential User ID. Display-only — no endpoint
    // accepts it as input, so it can never be changed through the API.
    // MUST be a JSON number: node-pg returns the bigint column as a
    // string, and the app's original parser cast it with `as num?`,
    // which threw on every login/register response (the real cause of
    // the Dec 10 login freeze). The app now parses leniently too, but
    // the wire format stays numeric for any older build.
    user_no: u.user_no == null ? null : Number(u.user_no),
    // avatar_data: base64 JPEG from user_profiles, present only when the
    // caller joined the profile row (GET/PUT /auth/me, login). NULL/absent
    // everywhere else (e.g. admin lists) so list payloads stay small.
    avatar_data: u.avatar_data ?? null,
    // Payment Profiles (owner/admin contexts only).
    bkash_phone: u.bkash_phone ?? null, bkash_match_pin: u.bkash_match_pin ?? null,
    nagad_phone: u.nagad_phone ?? null, nagad_match_pin: u.nagad_match_pin ?? null,
    last_seen_at: u.last_seen_at ?? null,
    is_online: Boolean(u.last_seen_at && Date.now() - new Date(u.last_seen_at).getTime() < 120000),
    isOnline: Boolean(u.last_seen_at && Date.now() - new Date(u.last_seen_at).getTime() < 120000),
    lastSeenAt: u.last_seen_at ?? null,
    // Work/money summary (present when admin queries join wallets/submissions)
    total_earned: u.total_earned_paisa == null ? null : Number(u.total_earned_paisa) / 100,
    totalEarned: u.total_earned_paisa == null ? null : Number(u.total_earned_paisa) / 100,
    approved_tasks: u.approved_tasks == null ? null : Number(u.approved_tasks),
    approvedTasks: u.approved_tasks == null ? null : Number(u.approved_tasks),
    current_balance: u.available_paisa == null ? null : Number(u.available_paisa) / 100,
    currentBalance: u.available_paisa == null ? null : Number(u.available_paisa) / 100,
    total_withdrawn: u.total_withdrawn_paisa == null ? null : Number(u.total_withdrawn_paisa) / 100,
    totalWithdrawn: u.total_withdrawn_paisa == null ? null : Number(u.total_withdrawn_paisa) / 100,
    bkashPhone: u.bkash_phone ?? null, bkashMatchPin: u.bkash_match_pin ?? null, bkashProfileName: u.bkash_profile_name ?? null,
    nagadPhone: u.nagad_phone ?? null, nagadMatchPin: u.nagad_match_pin ?? null, nagadProfileName: u.nagad_profile_name ?? null,
    // Telegram join gate state: linked = the user /start-ed the bot with
    // their personal code; joined = the server verified channel membership
    // (telegram_joined_at set only by POST /telegram/verify). The raw
    // Telegram user id itself is never exposed.
    telegram_linked: Boolean(u.telegram_user_id),
    telegram_joined: Boolean(u.telegram_joined_at),
    // camelCase aliases: the Flutter app's AppUser.fromJson parses these keys.
    name: u.full_name, email: u.gmail, whatsapp: u.whatsapp_number,
    referralCode: u.referral_code, verified: u.is_verified === true,
    createdAt: u.created_at,
    userNo: u.user_no == null ? null : Number(u.user_no),
    avatarData: u.avatar_data ?? null,
    telegramLinked: Boolean(u.telegram_user_id),
    telegramJoined: Boolean(u.telegram_joined_at),
  };
}
function asyncRoute(fn) {
  return (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);
}

module.exports = { toPaisa, toTaka, txRef, referralCodeFor, sha256, fail, requireFields, isEmail, pageParams, audit, walletView, userView, asyncRoute };
