'use strict';
const express = require('express');
const { pool } = require('../db');
const config = require('../config');
const { requireAuth } = require('../middleware/auth');
const { toTaka, asyncRoute } = require('../utils');

const router = express.Router();

router.get('/me', requireAuth, asyncRoute(async (req, res) => {
  const code = req.user.referral_code;
  const stats = (await pool.query(
    `SELECT COUNT(*)::int AS total,
            COALESCE(SUM(reward_paisa) FILTER (WHERE status='approved'),0) AS earned
     FROM referrals WHERE referrer_user_id=$1`, [req.user.id]
  )).rows[0];
  const { rows } = await pool.query(
    `SELECT r.id, r.status, r.reward_paisa, r.created_at, u.full_name AS referred_name
     FROM referrals r JOIN users u ON u.id=r.referred_user_id
     WHERE r.referrer_user_id=$1 ORDER BY r.created_at DESC LIMIT 100`, [req.user.id]
  );
  const link = `${config.appPublicUrl}/register?ref=${code}`;
  const totalBonus = toTaka(stats.earned);
  res.json({
    referral_code: code,
    referral_link: link,
    total_referrals: stats.total,
    total_bonus: totalBonus,
    // camelCase aliases: the Flutter app's ReferralInfo.fromJson parses these.
    code, referralCode: code, link, referralLink: link,
    totalReferrals: stats.total, totalBonus, totalReferralEarnings: totalBonus,
    referrals: rows.map((r) => ({ id: r.id, referred_name: r.referred_name, status: r.status, reward: toTaka(r.reward_paisa), created_at: r.created_at })),
  });
}));

module.exports = router;
