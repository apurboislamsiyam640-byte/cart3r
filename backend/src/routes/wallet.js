'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { walletView, toTaka, pageParams, asyncRoute } = require('../utils');

const router = express.Router();

// Balances are server-controlled: there is deliberately NO endpoint that
// lets a client set or adjust its own balance.
router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM wallets WHERE user_id=$1', [req.user.id]);
  res.json({ wallet: walletView(rows[0]) });
}));

router.get('/transactions', requireAuth, asyncRoute(async (req, res) => {
  const { limit, offset } = pageParams(req);
  const { rows } = await pool.query(
    'SELECT * FROM transactions WHERE user_id=$1 ORDER BY created_at DESC LIMIT $2 OFFSET $3',
    [req.user.id, limit, offset]
  );
  res.json({
    transactions: rows.map((t) => ({
      id: t.id, type: t.type, amount: toTaka(t.amount_paisa),
      balance_after: toTaka(t.balance_after_paisa), ref: t.ref,
      related_type: t.related_type, related_id: t.related_id, note: t.note, created_at: t.created_at,
    })),
  });
}));

module.exports = router;
