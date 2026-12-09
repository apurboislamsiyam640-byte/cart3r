'use strict';
const express = require('express');
const { withTx, getSetting } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { toTaka, asyncRoute } = require('../utils');
const { credit } = require('./auth');

const router = express.Router();

// ---------------------------------------------------------------------------
// POST /api/rewards/daily-bonus — claim today's daily bonus.
//
// The amount is the admin-editable `daily_bonus_paisa` setting (0 = off).
// "Today" is the Asia/Dhaka calendar day. The claim is claimed atomically:
// a single conditional upsert stamps user_profiles.last_daily_reward_date
// only when it is not already today, so concurrent double-taps cannot both
// win. The wallet credit + ledger row happen in the same transaction.
//
// App contract (Home screen): on success it reads result['message'] from the
// 200 body. For the expected negative outcomes it shows the `message` field
// of the error body, so those are returned directly as JSON (not thrown —
// the global error handler emits { error }, which the app does not read).
// ---------------------------------------------------------------------------
router.post('/daily-bonus', requireAuth, asyncRoute(async (req, res) => {
  let outcome;
  await withTx(async (client) => {
    const amountPaisa = Number(await getSetting(client, 'daily_bonus_paisa', 0));
    if (!amountPaisa || amountPaisa <= 0) { outcome = { kind: 'disabled' }; return; }

    const claim = await client.query(
      `INSERT INTO user_profiles(user_id, last_daily_reward_date)
       VALUES ($1, (now() AT TIME ZONE 'Asia/Dhaka')::date)
       ON CONFLICT (user_id) DO UPDATE
         SET last_daily_reward_date = EXCLUDED.last_daily_reward_date, updated_at = now()
         WHERE user_profiles.last_daily_reward_date IS NULL
            OR user_profiles.last_daily_reward_date < EXCLUDED.last_daily_reward_date
       RETURNING user_id`,
      [req.user.id]
    );
    if (!claim.rows.length) { outcome = { kind: 'already_claimed' }; return; }

    await credit(client, req.user.id, 'daily_bonus', amountPaisa, 'daily_bonus', null, 'Daily bonus');
    const w = await client.query('SELECT available_paisa FROM wallets WHERE user_id=$1', [req.user.id]);
    outcome = { kind: 'claimed', amountPaisa, balancePaisa: w.rows.length ? Number(w.rows[0].available_paisa) : null };
  });

  if (outcome.kind === 'disabled') {
    return res.status(400).json({ claimed: false, message: 'Daily bonus is not available right now.' });
  }
  if (outcome.kind === 'already_claimed') {
    return res.status(409).json({
      claimed: false, alreadyClaimed: true,
      message: "You have already claimed today's daily bonus. Come back tomorrow.",
    });
  }
  res.json({
    claimed: true,
    alreadyClaimed: false,
    amount: toTaka(outcome.amountPaisa),
    balance: outcome.balancePaisa == null ? null : toTaka(outcome.balancePaisa),
    message: `Daily bonus of ৳${toTaka(outcome.amountPaisa)} added to your wallet.`,
  });
}));

module.exports = router;
