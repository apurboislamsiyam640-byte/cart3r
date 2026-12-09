'use strict';
const express = require('express');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const { pool, withTx, getSetting } = require('../db');
const { signToken, requireAuth } = require('../middleware/auth');
const { requireFields, isEmail, fail, referralCodeFor, txRef, sha256, audit, userView } = require('../utils');
const { createNotification } = require('../services/notifications');
const telegram = require('../services/telegram');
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

    telegram.notifyAdmin(telegram.events.newRegistration(newUser)).catch(() => {});
    if (flaggedReferral) telegram.notifyAdmin(telegram.events.referralFlagged(flaggedReferral)).catch(() => {});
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
      if (shouldLock) telegram.notifyAdmin(telegram.events.suspiciousLogin(user, req.ip)).catch(() => {});
      throw fail(401, shouldLock
        ? 'Too many failed attempts. Account locked temporarily and the admin has been alerted.'
        : `Invalid credentials. Warning: account will lock after ${config.maxFailedLogins} failed attempts.`);
    }
    await pool.query('UPDATE users SET failed_login_count=0, locked_until=NULL, last_login_at=now(), updated_at=now() WHERE id=$1', [user.id]);
    await audit(pool, user.id, 'user.login', 'user', user.id, req.ip, {});
    res.json({ token: signToken(user), user: userView(user) });
  } catch (err) { next(err); }
});

// ------------------------------------------------------- session / profile
// The app parses this response directly as the user object (AppUser.fromJson),
// so it is returned flat rather than wrapped in { user: ... }.
router.get('/me', requireAuth, (req, res) => res.json(userView(req.user)));

router.put('/me', requireAuth, async (req, res, next) => {
  try {
    const b = req.body || {};
    const fields = {};
    if (b.full_name) fields.full_name = String(b.full_name).trim();
    if (Object.keys(fields).length) {
      await pool.query('UPDATE users SET full_name=$2, updated_at=now() WHERE id=$1', [req.user.id, fields.full_name]);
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
    const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [req.user.id]);
    res.json({ user: userView(rows[0]) });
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

// ------------------------------------------- password reset (stub for v1)
// No mail provider is configured, so no real e-mail is sent and no fake
// credentials exist. The token (hashed, 1h expiry) is created; in
// development it is printed to the SERVER console only, never returned to
// arbitrary callers. Wire a real provider via MAIL_ENABLED to go live.
router.post('/forgot-password', async (req, res, next) => {
  try {
    const gmail = String((req.body || {}).gmail || '').toLowerCase().trim();
    if (gmail) {
      const { rows } = await pool.query('SELECT id FROM users WHERE gmail=$1', [gmail]);
      if (rows.length) {
        const token = crypto.randomBytes(32).toString('hex');
        await pool.query('UPDATE users SET password_reset_token_hash=$2, password_reset_expires=$3 WHERE id=$1',
          [rows[0].id, sha256(token), new Date(Date.now() + 3600000)]);
        if (!config.mailEnabled && config.nodeEnv === 'development') {
          console.log(`[dev] password reset token for ${gmail}: ${token}`);
        } else if (config.mailEnabled) {
          console.log('[mail] TODO: send reset e-mail via configured provider for', gmail);
        }
      }
    }
    res.json({ ok: true, message: 'If an account exists for that Gmail, a reset link has been sent.' });
  } catch (err) { next(err); }
});

router.post('/reset-password', async (req, res, next) => {
  try {
    const b = req.body || {};
    requireFields(b, ['token', 'new_password']);
    if (String(b.new_password).length < 6) throw fail(400, 'Password must be at least 6 characters');
    const { rows } = await pool.query(
      'SELECT id FROM users WHERE password_reset_token_hash=$1 AND password_reset_expires > now()', [sha256(b.token)]
    );
    if (!rows.length) throw fail(400, 'Invalid or expired reset token');
    await pool.query(
      'UPDATE users SET password_hash=$2, password_reset_token_hash=NULL, password_reset_expires=NULL, failed_login_count=0, locked_until=NULL, updated_at=now() WHERE id=$1',
      [rows[0].id, await bcrypt.hash(String(b.new_password), 12)]
    );
    res.json({ ok: true });
  } catch (err) { next(err); }
});

router.post('/logout', requireAuth, (req, res) => {
  // JWTs are stateless: the app deletes its stored token. Server-side
  // revocation (token denylist) is a documented v2 item.
  res.json({ ok: true });
});

module.exports = router;
module.exports.credit = credit;
