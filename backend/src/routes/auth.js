'use strict';
const express = require('express');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const { pool, withTx, getSetting } = require('../db');
const { signToken, requireAuth } = require('../middleware/auth');
const { requireFields, isEmail, fail, referralCodeFor, txRef, sha256, audit, userView } = require('../utils');
const { createNotification } = require('../services/notifications');
const telegram = require('../services/telegram');
const { sendPushToUsers } = require('../services/push');
const mailer = require('../services/mailer');
const config = require('../config');

const router = express.Router();

/** Credit a wallet inside an open transaction and write its ledger row. */
async function credit(client, userId, type, amountPaisa, relatedType, relatedId, note) {
  if (!amountPaisa || amountPaisa <= 0) return;
  const col = { welcome_bonus: 'welcome_bonus_paisa', referral_bonus: 'referral_earnings_paisa', task_reward: 'task_earnings_paisa' }[type];
  const extra = col ? `, ${col} = ${col} + $2` : '';
  const { rows } = await client.query(
    `UPDATE wallets SET available_paisa = available_paisa + $2, updated_at = now() ${extra}
     WHERE user_id = $1 RETURNING available_paisa`,
    [userId, amountPaisa]
  );
  await client.query(
    `INSERT INTO transactions(user_id, type, amount_paisa, balance_after_paisa, ref, related_type, related_id, note)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
    [userId, type, amountPaisa, rows[0].available_paisa, txRef(), relatedType || null, relatedId || null, note || null]
  );
}

// ------------------------------------------------------------- register
router.post('/register', async (req, res, next) => {
  try {
    const b = req.body || {};
    // Accept the Flutter app's field names as aliases of the canonical ones.
    if (b.name !== undefined && b.full_name === undefined) b.full_name = b.name;
    if (b.email !== undefined && b.gmail === undefined) b.gmail = b.email;
    if (b.whatsapp !== undefined && b.whatsapp_number === undefined) b.whatsapp_number = b.whatsapp;
    if (b.referralCode !== undefined && b.referral_code === undefined) b.referral_code = b.referralCode;
    if (b.appInstanceId !== undefined && b.app_instance_id === undefined) b.app_instance_id = b.appInstanceId;
    requireFields(b, ['full_name', 'gmail', 'whatsapp_number', 'password']);
    const gmail = String(b.gmail).toLowerCase().trim();
    const whatsapp = String(b.whatsapp_number).trim();
    if (!isEmail(gmail)) throw fail(400, 'Invalid gmail address');
    if (String(b.password).length < 6) throw fail(400, 'Password must be at least 6 characters');
    const appInstanceId = b.app_instance_id ? String(b.app_instance_id).slice(0, 200) : null;

    const passwordHash = await bcrypt.hash(String(b.password), 12);
    let newUser; let flaggedReferral = null;

    await withTx(async (client) => {
      const dup = await client.query('SELECT id FROM users WHERE gmail=$1 OR whatsapp_number=$2', [gmail, whatsapp]);
      if (dup.rows.length) throw fail(409, 'Gmail or WhatsApp number is already registered');

      // Resolve referral code (optional). Self-referral is impossible for a
      // brand-new account, but a code belonging to a banned account is ignored.
      let referrer = null;
      if (b.referral_code) {
        const r = await client.query("SELECT * FROM users WHERE referral_code=$1 AND status='active'", [String(b.referral_code).trim()]);
        if (r.rows.length) referrer = r.rows[0];
      }

      const welcomePaisa = Number(await getSetting(client, 'welcome_bonus_paisa', 5000));
      const referralPaisa = Number(await getSetting(client, 'referral_bonus_paisa', 2000));

      const ins = await client.query(
        `INSERT INTO users(full_name, gmail, whatsapp_number, password_hash, referral_code, referred_by_user_id, app_instance_id)
         VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
        [String(b.full_name).trim(), gmail, whatsapp, passwordHash, referralCodeFor(), referrer ? referrer.id : null, appInstanceId]
      );
      newUser = ins.rows[0];
      await client.query('INSERT INTO user_profiles(user_id) VALUES ($1)', [newUser.id]);
      await client.query('INSERT INTO wallets(user_id) VALUES ($1)', [newUser.id]);

      // Welcome bonus — exactly once, in the same transaction as registration.
      await credit(client, newUser.id, 'welcome_bonus', welcomePaisa, 'user', newUser.id, 'Welcome bonus');

      if (referrer) {
        // Advisory device check: same app instance id as the referrer (or any
        // existing account) => hold the referral for admin review, do not pay.
        let deviceMatch = false;
        if (appInstanceId) {
          const dm = await client.query('SELECT id FROM users WHERE app_instance_id=$1 AND id<>$2 LIMIT 1', [appInstanceId, newUser.id]);
          deviceMatch = dm.rows.length > 0;
        }
        const refIns = await client.query(
          `INSERT INTO referrals(referrer_user_id, referred_user_id, referral_code, status, reward_paisa, device_match_flag)
           VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
          [referrer.id, newUser.id, String(b.referral_code).trim(), deviceMatch ? 'pending' : 'approved', deviceMatch ? 0 : referralPaisa, deviceMatch]
        );
        if (deviceMatch) {
          flaggedReferral = refIns.rows[0];
        } else {
          await credit(client, referrer.id, 'referral_bonus', referralPaisa, 'referral', refIns.rows[0].id, 'Referral bonus');
          await createNotification(client, { userId: referrer.id, type: 'referral_bonus', title: 'Referral bonus received', body: `You received ৳${referralPaisa / 100} referral bonus.` });
        }
      }
      await createNotification(client, { userId: newUser.id, type: 'welcome_bonus', title: 'Welcome to CART3R', body: `Welcome bonus ৳${welcomePaisa / 100} added to your wallet.` });
      await audit(client, newUser.id, 'user.register', 'user', newUser.id, req.ip, {});
    });

    await telegram.notifyAdmin(telegram.events.newRegistration(newUser)).catch(() => {});
    if (flaggedReferral) await telegram.notifyAdmin(telegram.events.referralFlagged(flaggedReferral)).catch(() => {});
    // Announce the new user to everyone else (v1.3.6): one in-app
    // notification row per OTHER active user (bulk INSERT..SELECT on
    // notifications(user_id,type,title,body,data)) plus an FCM push to
    // exactly those users, data {type:'new_user', userId}. AWAITED —
    // serverless freeze would kill a fire-and-forget send — but wrapped
    // so it can NEVER fail the registration, which is already committed.
    try {
      const title = 'নতুন ইউজার যোগ দিয়েছে / New user joined';
      const body = `${newUser.full_name} অ্যাপে যোগ দিয়েছেন / ${newUser.full_name} joined the app`;
      const data = {
        userId: newUser.id,
        userNo: newUser.user_no == null ? null : Number(newUser.user_no),
      };
      const { rows: recipients } = await pool.query(
        `INSERT INTO notifications(user_id, type, title, body, data)
         SELECT id, 'new_user', $2, $3, $4::jsonb
           FROM users WHERE id <> $1 AND status = 'active'
         RETURNING user_id`,
        [newUser.id, title, body, JSON.stringify(data)]
      );
      await sendPushToUsers(recipients.map((r) => r.user_id), {
        title,
        body,
        data: { type: 'new_user', userId: newUser.id },
      });
    } catch (err) {
      console.error(`[auth] new-user announcement failed: ${err && err.message ? err.message : 'unknown error'}`);
    }
    res.status(201).json({ token: signToken(newUser), user: userView(newUser) });
  } catch (err) { next(err); }
});

// ---------------------------------------------------------------- login
router.post('/login', async (req, res, next) => {
  try {
    const b = req.body || {};
    requireFields(b, ['identifier', 'password']); // identifier = gmail OR whatsapp number
    const identifier = String(b.identifier).trim();
    const { rows } = await pool.query(
      'SELECT * FROM users WHERE lower(gmail)=lower($1) OR whatsapp_number=$1', [identifier]
    );
    const user = rows[0];
    if (!user) throw fail(401, 'Invalid credentials');
    if (user.status === 'banned') throw fail(403, 'Account is banned');
    if (user.locked_until && new Date(user.locked_until) > new Date()) {
      throw fail(423, 'Account temporarily locked due to repeated failed logins. Try again later.');
    }
    const ok = await bcrypt.compare(String(b.password), user.password_hash);
    if (!ok) {
      const count = user.failed_login_count + 1;
      const shouldLock = count >= config.maxFailedLogins;
      await pool.query(
        'UPDATE users SET failed_login_count=$2, locked_until=$3, updated_at=now() WHERE id=$1',
        [user.id, shouldLock ? 0 : count, shouldLock ? new Date(Date.now() + config.lockoutMinutes * 60000) : null]
      );
      await audit(pool, user.id, 'user.login_failed', 'user', user.id, req.ip, { count });
      if (shouldLock) await telegram.notifyAdmin(telegram.events.suspiciousLogin(user, req.ip)).catch(() => {});
      throw fail(401, shouldLock
        ? 'Too many failed attempts. Account locked temporarily and the admin has been alerted.'
        : `Invalid credentials. Warning: account will lock after ${config.maxFailedLogins} failed attempts.`);
    }
    await pool.query('UPDATE users SET failed_login_count=0, locked_until=NULL, last_login_at=now(), updated_at=now() WHERE id=$1', [user.id]);
    await audit(pool, user.id, 'user.login', 'user', user.id, req.ip, {});
    // Keep the login response SMALL: the profile photo (base64, up to
    // ~400 KB) is deliberately NOT included here — on slow mobile networks
    // a large login response can fail to arrive and the app then reports a
    // false "server unreachable" error even though the login succeeded.
    // The app fetches the photo via GET /auth/me (session restore/profile).
    const profile = await userWithProfile(user.id);
    const view = userView(profile);
    view.avatar_data = null;
    view.avatarData = null;
    res.json({ token: signToken(user), user: view });
  } catch (err) { next(err); }
});

// ------------------------------------------------------- session / profile
/** users row + the profile's avatar_data (base64 JPEG) merged in. */
async function userWithProfile(userId) {
  const { rows } = await pool.query(
    `SELECT u.*, p.avatar_data FROM users u
       LEFT JOIN user_profiles p ON p.user_id = u.id
      WHERE u.id=$1`,
    [userId]
  );
  return rows[0];
}

// The app parses this response directly as the user object (AppUser.fromJson),
// so it is returned flat rather than wrapped in { user: ... }.
router.get('/me', requireAuth, async (req, res, next) => {
  try {
    res.json(userView(await userWithProfile(req.user.id)));
  } catch (err) { next(err); }
});

// Max decoded size of an uploaded profile photo (the app downscales to
// 512x512 JPEG ~80% quality, which lands far below this cap).
const AVATAR_MAX_BYTES = 300 * 1024;

router.put('/me', requireAuth, async (req, res, next) => {
  try {
    const b = req.body || {};

    // Full name — accepts the app's `name`/`fullName` aliases.
    const rawName = b.full_name !== undefined ? b.full_name
      : (b.name !== undefined ? b.name : b.fullName);
    if (rawName !== undefined) {
      const name = String(rawName).trim();
      if (name.length < 2 || name.length > 60) {
        throw fail(400, 'Name must be between 2 and 60 characters');
      }
      await pool.query('UPDATE users SET full_name=$2, updated_at=now() WHERE id=$1',
        [req.user.id, name]);
    }

    // Profile photo — base64 JPEG in `avatarData` (or `avatar_data`), stored
    // as text in user_profiles.avatar_data. The server runs on serverless,
    // which has no durable filesystem, so the photo cannot be a file.
    // An empty string / null clears the photo.
    const rawAvatar = b.avatarData !== undefined ? b.avatarData : b.avatar_data;
    if (rawAvatar !== undefined) {
      let avatarValue = null;
      if (rawAvatar !== null && String(rawAvatar).trim() !== '') {
        let s = String(rawAvatar).trim();
        const dataUri = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.*)$/s);
        if (dataUri) s = dataUri[1];
        s = s.replace(/\s+/g, '');
        if (!/^[A-Za-z0-9+/]+={0,2}$/.test(s) || s.length % 4 !== 0) {
          throw fail(400, 'Invalid profile photo data');
        }
        const buf = Buffer.from(s, 'base64');
        if (buf.length === 0 || buf.length > AVATAR_MAX_BYTES) {
          throw fail(400, 'Profile photo is too large (max 300 KB)');
        }
        if (!(buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF)) {
          throw fail(400, 'Profile photo must be a JPEG image');
        }
        avatarValue = s;
      }
      await pool.query(
        `INSERT INTO user_profiles(user_id, avatar_data) VALUES ($1,$2)
         ON CONFLICT (user_id) DO UPDATE SET avatar_data=$2, updated_at=now()`,
        [req.user.id, avatarValue]
      );
    }

    if (b.avatar_url !== undefined || b.address !== undefined || b.language !== undefined) {
      await pool.query(
        `INSERT INTO user_profiles(user_id, avatar_url, address, language) VALUES ($1,$2,$3,COALESCE($4,'bn'))
         ON CONFLICT (user_id) DO UPDATE SET
           avatar_url=COALESCE($2, user_profiles.avatar_url),
           address=COALESCE($3, user_profiles.address),
           language=COALESCE($4, user_profiles.language), updated_at=now()`,
        [req.user.id, b.avatar_url || null, b.address || null, b.language || null]
      );
    }
    await audit(pool, req.user.id, 'user.update_profile', 'user', req.user.id, req.ip, {});
    // Flat userView, same shape as GET /me (the app parses it directly).
    res.json(userView(await userWithProfile(req.user.id)));
  } catch (err) { next(err); }
});

router.post('/change-password', requireAuth, async (req, res, next) => {
  try {
    const b = req.body || {};
    // Accept the Flutter app's camelCase field names as aliases.
    if (b.currentPassword !== undefined && b.current_password === undefined) b.current_password = b.currentPassword;
    if (b.newPassword !== undefined && b.new_password === undefined) b.new_password = b.newPassword;
    requireFields(b, ['current_password', 'new_password']);
    if (String(b.new_password).length < 6) throw fail(400, 'Password must be at least 6 characters');
    if (!(await bcrypt.compare(String(b.current_password), req.user.password_hash))) throw fail(401, 'Current password is incorrect');
    await pool.query('UPDATE users SET password_hash=$2, updated_at=now() WHERE id=$1',
      [req.user.id, await bcrypt.hash(String(b.new_password), 12)]);
    await audit(pool, req.user.id, 'user.change_password', 'user', req.user.id, req.ip, {});
    res.json({ ok: true });
  } catch (err) { next(err); }
});

// ------------------------------------------- password reset (e-mail code)
// Flow: POST /forgot-password {gmail} -> a 6-digit code is e-mailed to the
// account's Gmail (see services/mailer.js); only its sha256 hash is stored,
// in the existing password_reset_token_hash column, with the expiry in
// password_reset_expires (10 minutes). POST /reset-password
// {gmail, code, newPassword} verifies the hash + expiry and sets the new
// password. The code is single-use.
//
// Anti-abuse notes:
// - /forgot-password ALWAYS returns the same generic response, whether or
//   not the account exists (no account enumeration).
// - A new code is issued at most once per 60 seconds per account, and a
//   code is invalidated after 5 wrong attempts. Both counters are kept in
//   in-memory Maps (per server instance): simple by design — on serverless
//   cold starts they reset, but the hashed code + its DB expiry remain the
//   real protection. The global auth rate limiter in index.js also applies.
const RESET_CODE_TTL_MS = 10 * 60 * 1000;
const RESET_REISSUE_MS = 60 * 1000;
const RESET_MAX_ATTEMPTS = 5;
const resetIssueTimes = new Map(); // userId -> ms timestamp of last code issue
const resetAttempts = new Map();   // userId -> consecutive failed code attempts

router.post('/forgot-password', async (req, res, next) => {
  try {
    const b = req.body || {};
    const gmail = String(b.gmail || b.email || '').toLowerCase().trim();
    if (gmail && isEmail(gmail)) {
      const { rows } = await pool.query('SELECT id FROM users WHERE gmail=$1', [gmail]);
      if (rows.length) {
        const userId = rows[0].id;
        if (Date.now() - (resetIssueTimes.get(userId) || 0) >= RESET_REISSUE_MS) {
          const code = String(crypto.randomInt(100000, 1000000));
          await pool.query('UPDATE users SET password_reset_token_hash=$2, password_reset_expires=$3 WHERE id=$1',
            [userId, sha256(code), new Date(Date.now() + RESET_CODE_TTL_MS)]);
          resetIssueTimes.set(userId, Date.now());
          resetAttempts.delete(userId);
          const sent = await mailer.sendPasswordResetCode(gmail, code);
          if (!sent && config.nodeEnv === 'development') {
            // Dev convenience (same as the old stub): without SMTP configured
            // the code is visible in the SERVER console only, never in the API.
            console.log(`[dev] password reset code for ${gmail}: ${code}`);
          }
        }
      }
    }
    res.json({ ok: true, message: 'If an account exists for that Gmail, a reset code has been sent.' });
  } catch (err) { next(err); }
});

router.post('/reset-password', async (req, res, next) => {
  try {
    const b = req.body || {};
    const gmail = String(b.gmail || b.email || '').toLowerCase().trim();
    const code = String(b.code || b.token || '').trim();
    const newPassword = b.new_password != null ? b.new_password : b.newPassword;
    // Respond with { message } directly (not the global { error } shape):
    // the app reads `message` on failures, so the user sees the real reason.
    if (!gmail || !code || newPassword == null || newPassword === '') {
      return res.status(400).json({ message: 'Gmail, reset code and new password are required' });
    }
    if (String(newPassword).length < 6) {
      return res.status(400).json({ message: 'Password must be at least 6 characters' });
    }
    const { rows } = await pool.query(
      'SELECT id, password_reset_token_hash, password_reset_expires FROM users WHERE gmail=$1', [gmail]
    );
    const user = rows[0];
    const codeValid = Boolean(user && user.password_reset_token_hash &&
      user.password_reset_expires && new Date(user.password_reset_expires) > new Date() &&
      user.password_reset_token_hash === sha256(code));
    if (!codeValid) {
      // Count wrong codes against a live (unexpired) code; burn it after
      // RESET_MAX_ATTEMPTS so a 6-digit code cannot be brute-forced.
      if (user && user.password_reset_token_hash &&
          user.password_reset_expires && new Date(user.password_reset_expires) > new Date()) {
        const attempts = (resetAttempts.get(user.id) || 0) + 1;
        if (attempts >= RESET_MAX_ATTEMPTS) {
          await pool.query('UPDATE users SET password_reset_token_hash=NULL, password_reset_expires=NULL WHERE id=$1',
            [user.id]);
          resetAttempts.delete(user.id);
        } else {
          resetAttempts.set(user.id, attempts);
        }
      }
      return res.status(400).json({ message: 'Invalid or expired reset code' });
    }
    await pool.query(
      'UPDATE users SET password_hash=$2, password_reset_token_hash=NULL, password_reset_expires=NULL, failed_login_count=0, locked_until=NULL, updated_at=now() WHERE id=$1',
      [user.id, await bcrypt.hash(String(newPassword), 12)]
    );
    resetAttempts.delete(user.id);
    resetIssueTimes.delete(user.id);
    res.json({ ok: true, message: 'Password has been reset. Please log in with your new password.' });
  } catch (err) { next(err); }
});

router.post('/logout', requireAuth, (req, res) => {
  // JWTs are stateless: the app deletes its stored token. Server-side
  // revocation (token denylist) is a documented v2 item.
  res.json({ ok: true });
});

module.exports = router;
module.exports.credit = credit;
