'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { createNotification } = require('../services/notifications');
const telegram = require('../services/telegram');

// ---------------------------------------------------------------------------
// In-app support chat. One flat support_messages stream per user:
//   user side  — GET/POST /api/support/my          (router below)
//   admin side — GET/POST /api/admin/support[...]  (adminRouter below)
// Opening a thread marks the OTHER side's messages as read, which is what
// drives the unread badges on both sides. WhatsApp remains a separate,
// additional contact channel — nothing here replaces it.
// ---------------------------------------------------------------------------

function supportMessageView(m) {
  if (!m) return null;
  return {
    id: m.id, user_id: m.user_id, sender: m.sender, message: m.message,
    read_by_admin_at: m.read_by_admin_at, read_by_user_at: m.read_by_user_at,
    created_at: m.created_at,
    // camelCase aliases: the Flutter app parses these keys.
    userId: m.user_id, readByAdminAt: m.read_by_admin_at,
    readByUserAt: m.read_by_user_at, createdAt: m.created_at,
  };
}

function cleanMessage(body) {
  const text = String((body || {}).message || '').trim();
  if (!text) throw fail(400, 'Message is required');
  if (text.length > 2000) throw fail(400, 'Message is too long (max 2000 characters)');
  return text;
}

async function fetchThread(userId) {
  const { rows } = await pool.query(
    'SELECT * FROM support_messages WHERE user_id=$1 ORDER BY created_at ASC, id ASC',
    [userId]
  );
  return rows.map(supportMessageView);
}

// ------------------------------------------------------------- user side
const router = express.Router();

router.get('/my', requireAuth, asyncRoute(async (req, res) => {
  // Opening the conversation marks every admin reply as read by the user.
  await pool.query(
    `UPDATE support_messages SET read_by_user_at=now()
     WHERE user_id=$1 AND sender='admin' AND read_by_user_at IS NULL`,
    [req.user.id]
  );
  const list = await fetchThread(req.user.id);
  res.json({ messages: list, items: list });
}));

router.post('/my', requireAuth, asyncRoute(async (req, res) => {
  const text = cleanMessage(req.body);
  const { rows } = await pool.query(
    `INSERT INTO support_messages(user_id, sender, message) VALUES ($1,'user',$2) RETURNING *`,
    [req.user.id, text]
  );
  // Best-effort Telegram alert so the admin notices quickly (fire and
  // forget — never block or fail the user's send because of it).
  telegram.notifyAdmin(
    `💬 <b>New support message</b>\nFrom: ${req.user.full_name} (#${req.user.user_no ?? '?'})\n${text.slice(0, 300)}`
  ).catch(() => {});
  res.json({ message: supportMessageView(rows[0]) });
}));

// ------------------------------------------------------------ admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// Conversation list: one row per user who has ever messaged support.
adminRouter.get('/', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id AS user_id, u.full_name, u.user_no,
            lm.message AS last_message, lm.sender AS last_sender,
            lm.created_at AS last_message_at,
            (SELECT COUNT(*)::int FROM support_messages sm
              WHERE sm.user_id = u.id AND sm.sender='user'
                AND sm.read_by_admin_at IS NULL) AS unread_count
       FROM users u
       JOIN LATERAL (
         SELECT message, sender, created_at FROM support_messages
          WHERE user_id = u.id ORDER BY created_at DESC LIMIT 1
       ) lm ON true
      ORDER BY lm.created_at DESC`
  );
  const list = rows.map((r) => ({
    user_id: r.user_id, full_name: r.full_name, user_no: r.user_no,
    last_message: r.last_message, last_sender: r.last_sender,
    last_message_at: r.last_message_at, unread_count: r.unread_count,
    // camelCase aliases for the Flutter app.
    userId: r.user_id, userName: r.full_name, name: r.full_name,
    userNo: r.user_no == null ? null : Number(r.user_no), lastMessage: r.last_message, lastSender: r.last_sender,
    lastMessageAt: r.last_message_at, createdAt: r.last_message_at,
    unreadCount: r.unread_count,
  }));
  res.json({ conversations: list, items: list });
}));

// Full thread with one user; opening it marks the user's messages read.
adminRouter.get('/:userId', asyncRoute(async (req, res) => {
  const user = (await pool.query('SELECT id, full_name, user_no FROM users WHERE id=$1', [req.params.userId])).rows[0];
  if (!user) throw fail(404, 'User not found');
  await pool.query(
    `UPDATE support_messages SET read_by_admin_at=now()
     WHERE user_id=$1 AND sender='user' AND read_by_admin_at IS NULL`,
    [req.params.userId]
  );
  const list = await fetchThread(req.params.userId);
  res.json({
    user: { id: user.id, name: user.full_name, full_name: user.full_name, userNo: user.user_no == null ? null : Number(user.user_no), user_no: user.user_no == null ? null : Number(user.user_no) },
    messages: list, items: list,
  });
}));

// Admin reply: stored in the thread AND pushed as an in-app notification
// so the user notices even without opening the support screen.
adminRouter.post('/:userId', asyncRoute(async (req, res) => {
  const text = cleanMessage(req.body);
  const user = (await pool.query('SELECT id FROM users WHERE id=$1', [req.params.userId])).rows[0];
  if (!user) throw fail(404, 'User not found');
  const { rows } = await pool.query(
    `INSERT INTO support_messages(user_id, sender, message) VALUES ($1,'admin',$2) RETURNING *`,
    [req.params.userId, text]
  );
  await createNotification(pool, {
    userId: req.params.userId,
    type: 'support',
    title: 'সাপোর্ট থেকে উত্তর এসেছে',
    body: text.length > 120 ? `${text.slice(0, 120)}…` : text,
    data: { kind: 'support' },
  });
  await audit(pool, req.user.id, 'admin.support_reply', 'user', req.params.userId, req.ip, {});
  res.json({ message: supportMessageView(rows[0]) });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
module.exports.supportMessageView = supportMessageView;
