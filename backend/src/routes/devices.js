'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { fail, asyncRoute } = require('../utils');

// FCM device-token registration. A token identifies one app installation,
// not a person: if the same phone later logs in as another user, the row is
// reassigned to that user so pushes never go to the previous account.
const router = express.Router();
router.use(requireAuth);

function cleanToken(body) {
  const token = String((body || {}).token || '').trim();
  if (!token || token.length > 4096) {
    throw fail(400, 'A valid device token is required');
  }
  return token;
}

router.post('/token', asyncRoute(async (req, res) => {
  const token = cleanToken(req.body);
  const platform = String((req.body || {}).platform || 'android')
    .trim().slice(0, 50) || 'android';
  await pool.query(
    `INSERT INTO device_tokens(user_id, token, platform)
     VALUES ($1,$2,$3)
     ON CONFLICT (token) DO UPDATE
       SET user_id = EXCLUDED.user_id,
           platform = EXCLUDED.platform,
           updated_at = now()`,
    [req.user.id, token, platform]
  );
  res.json({ ok: true });
}));

// Logout cleanup: only the current user's own registration can be removed.
router.delete('/token', asyncRoute(async (req, res) => {
  const token = cleanToken(req.body);
  await pool.query(
    'DELETE FROM device_tokens WHERE token=$1 AND user_id=$2',
    [token, req.user.id]
  );
  res.json({ ok: true });
}));

module.exports = router;
