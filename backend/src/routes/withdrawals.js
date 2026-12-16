'use strict';
const express = require('express');
const { pool, withTx, getSetting } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { requireFields, fail, toPaisa, toTaka, txRef, audit, asyncRoute } = require('../utils');
const telegram = require('../services/telegram');

const router = express.Router();
const METHODS = ['bkash', 'nagad', 'rocket'];

function view(w) {
  return {
    id: w.id, method: w.method, account_number: w.account_number,
    amount: toTaka(w.amount_paisa), status: w.status, transaction_ref: w.transaction_ref,
    paid_at: w.paid_at, admin_note: w.admin_note, created_at: w.created_at,
    // camelCase aliases: the Flutter app's Withdrawal.fromJson parses these.
    accountNumber: w.account_number, createdAt: w.created_at,
    payment_phone: w.payment_phone ?? null, payment_match_pin: w.payment_match_pin ?? null,
    paymentPhone: w.payment_phone ?? null, paymentMatchPin: w.payment_match_pin ?? null,
    paymentProfileName: w.payment_profile_name ?? null,
  };
}

// Create: validates the admin-set minimum, then atomically moves the amount
// from available -> pending so it cannot be spent or withdrawn twice.
router.post('/', requireAuth, asyncRoute(async (req, res) => {
  const b = req.body || {};
  // Accept the Flutter app's camelCase field name as an alias.
  if (b.accountNumber !== undefined && b.account_number === undefined) b.account_number = b.accountNumber;
  requireFields(b, ['method', 'account_number', 'amount']);
  if (!METHODS.includes(b.method)) throw fail(400, 'Method must be bkash, nagad or rocket');
  const amountPaisa = toPaisa(b.amount);
  let withdrawal;
  await withTx(async (client) => {
    const minPaisa = Number(await getSetting(client, 'min_withdraw_paisa', 20000));
    if (amountPaisa < minPaisa) throw fail(400, `Minimum withdrawal is ৳${minPaisa / 100}`);
    // Withdraw unlock rule (owner decision, 2026-12-09): the user must have at
    // least N approved referrals. Pending/flagged referrals (e.g. same-device
    // signups held for admin review) do NOT count.
    const minRefs = Number(await getSetting(client, 'min_referrals_for_withdraw', 3));
    const refCount = Number((await client.query(
      "SELECT COUNT(*)::int AS c FROM referrals WHERE referrer_user_id=$1 AND status='approved'",
      [req.user.id]
    )).rows[0].c);
    if (refCount < minRefs) throw fail(400, `Withdraw করতে আগে ${minRefs} জন বন্ধুকে রেফার করুন। আপনার approved রেফার: ${refCount}/${minRefs}`);
    const w = (await client.query('SELECT * FROM wallets WHERE user_id=$1 FOR UPDATE', [req.user.id])).rows[0];
    if (!w || Number(w.available_paisa) < amountPaisa) throw fail(400, 'Insufficient available balance');
    const upd = await client.query(
      `UPDATE wallets SET available_paisa=available_paisa-$2, pending_paisa=pending_paisa+$2, updated_at=now()
       WHERE user_id=$1 RETURNING available_paisa`, [req.user.id, amountPaisa]
    );
    const pp = (await client.query(
      'SELECT bkash_phone, bkash_profile_name, bkash_match_pin, nagad_phone, nagad_profile_name, nagad_match_pin FROM users WHERE id=$1', [req.user.id]
    )).rows[0] || {};
    const snapPhone = b.method === 'bkash' ? pp.bkash_phone : b.method === 'nagad' ? pp.nagad_phone : null;
    const snapPin = b.method === 'bkash' ? pp.bkash_match_pin : b.method === 'nagad' ? pp.nagad_match_pin : null;
    const snapName = b.method === 'bkash' ? pp.bkash_profile_name : b.method === 'nagad' ? pp.nagad_profile_name : null;
    const ins = await client.query(
      `INSERT INTO withdrawals(user_id, method, account_number, amount_paisa, transaction_ref, payment_phone, payment_match_pin, payment_profile_name)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
      [req.user.id, b.method, String(b.account_number).trim(), amountPaisa, txRef('WD'),
       snapPhone || null, snapPin || null, snapName || null]
    );
    withdrawal = ins.rows[0];
    await client.query(
      `INSERT INTO transactions(user_id, type, amount_paisa, balance_after_paisa, ref, related_type, related_id, note)
       VALUES ($1,'withdraw_hold',$2,$3,$4,'withdrawal',$5,'Withdrawal requested')`,
      [req.user.id, -amountPaisa, upd.rows[0].available_paisa, withdrawal.transaction_ref, withdrawal.id]
    );
    await audit(client, req.user.id, 'withdraw.create', 'withdrawal', withdrawal.id, req.ip, { amount: amountPaisa });
  });
  await telegram.notifyAdmin(telegram.events.withdrawRequest(withdrawal)).catch(() => {});
  // The app parses this response directly as the withdrawal object.
  res.status(201).json(view(withdrawal));
}));

router.get('/mine', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'SELECT * FROM withdrawals WHERE user_id=$1 ORDER BY created_at DESC LIMIT 100', [req.user.id]
  );
  const list = rows.map(view);
  // `items` is the list key the Flutter app's list parser reads.
  res.json({ withdrawals: list, items: list });
}));

// Payment Profiles: bKash + Nagad, each Phone + Match Pin (Withdraw
// screen). Owner-only read/write; admin sees both via userView and the
// withdrawal snapshot. PUT body: {method:'bkash'|'nagad', phone, matchPin}
const PROFILE_COLS = { bkash: ['bkash_phone', 'bkash_profile_name', 'bkash_match_pin'], nagad: ['nagad_phone', 'nagad_profile_name', 'nagad_match_pin'] };
function profileView(r) {
  return {
    bkash: { phone: r.bkash_phone || null, profileName: r.bkash_profile_name || null, matchPin: r.bkash_match_pin || null },
    nagad: { phone: r.nagad_phone || null, profileName: r.nagad_profile_name || null, matchPin: r.nagad_match_pin || null },
  };
}
router.get('/payment-profile', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'SELECT bkash_phone, bkash_profile_name, bkash_match_pin, nagad_phone, nagad_profile_name, nagad_match_pin FROM users WHERE id=$1', [req.user.id]);
  res.json(profileView(rows[0] || {}));
}));

router.put('/payment-profile', requireAuth, asyncRoute(async (req, res) => {
  const b = req.body || {};
  const cols = PROFILE_COLS[b.method];
  if (!cols) throw fail(400, 'Method must be bkash or nagad');
  const phone = String(b.phone ?? '').trim();
  const matchPin = String(b.matchPin ?? b.match_pin ?? '').trim();
  const profileName = String(b.profileName ?? b.profile_name ?? '').trim();
  if (profileName.length < 2 || profileName.length > 80) throw fail(400, 'প্রোফাইলের নাম লিখুন / Enter profile name');
  if (!/^[+0-9][0-9\- ]{5,19}$/.test(phone)) throw fail(400, 'সঠিক ফোন নম্বর দিন / Enter a valid phone number');
  if (matchPin.length < 2 || matchPin.length > 32) throw fail(400, 'Match Pin ২-৩২ অক্ষরের হতে হবে / Match Pin must be 2-32 characters');
  const { rows } = await pool.query(
    `UPDATE users SET ${cols[0]}=$2, ${cols[1]}=$3, ${cols[2]}=$4, updated_at=now() WHERE id=$1
     RETURNING bkash_phone, bkash_profile_name, bkash_match_pin, nagad_phone, nagad_profile_name, nagad_match_pin`,
    [req.user.id, phone, profileName, matchPin]);
  await audit(pool, req.user.id, 'payment_profile.save', 'user', req.user.id, req.ip, { method: b.method });
  res.json(profileView(rows[0]));
}));

module.exports = router;
module.exports.view = view;
