'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { pageParams, asyncRoute } = require('../utils');

const router = express.Router();

router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const { limit, offset } = pageParams(req);
  const { rows } = await pool.query(
    `SELECT * FROM notifications WHERE user_id=$1 OR user_id IS NULL
     ORDER BY created_at DESC LIMIT $2 OFFSET $3`, [req.user.id, limit, offset]
  );
  // Map raw rows to the shape the Flutter app's AppNotification.fromJson
  // parses (isRead / createdAt), and expose the list under `items` as well —
  // that is the list key the app's list parser reads.
  const list = rows.map((n) => ({
    id: n.id, type: n.type, title: n.title, body: n.body, data: n.data,
    isRead: n.read_at != null, read: n.read_at != null, read_at: n.read_at,
    createdAt: n.created_at, created_at: n.created_at,
  }));
  res.json({ notifications: list, items: list });
}));

router.post('/:id/read', requireAuth, asyncRoute(async (req, res) => {
  await pool.query(
    'UPDATE notifications SET read_at=now() WHERE id=$1 AND (user_id=$2 OR user_id IS NULL)',
    [req.params.id, req.user.id]
  );
  res.json({ ok: true });
}));

module.exports = router;
