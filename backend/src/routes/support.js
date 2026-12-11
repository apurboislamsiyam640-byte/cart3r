'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { createNotification } = require('../services/notifications');
const telegram = require('../services/telegram');
const { cleanJpegImage } = require('../image');
const { sendPushToUsers } = require('../services/push');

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
  const deleted = m.is_deleted === true;
  return {
    id: m.id, user_id: m.user_id, sender: m.sender,
    // Deleted messages keep their place in the thread as a placeholder:
    // the app renders "This message was deleted" from isDeleted.
    message: deleted ? null : m.message,
    image_data: deleted ? null : (m.image_data ?? null),
    is_deleted: deleted,
    read_by_admin_at: m.read_by_admin_at, read_by_user_at: m.read_by_user_at,
    created_at: m.created_at,
    // camelCase aliases: the Flutter app parses these keys.
    userId: m.user_id, imageData: deleted ? null : (m.image_data ?? null),
    isDeleted: deleted,
    readByAdminAt: m.read_by_admin_at,
    readByUserAt: m.read_by_user_at, createdAt: m.created_at,
  };
}

// A support message is text, a photo (screenshot), or both. Text, when
// present, is 1-2000 chars; the photo is a base64 JPEG validated exactly
// like banners (<=800KB decoded, magic bytes) via ../image.
function cleanMessage(body) {
  const text = String((body || {}).message || '').trim();
  if (text.length > 2000) throw fail(400, 'মেসেজ অনেক বড় (সর্বোচ্চ ২০০০ অক্ষর)');
  const imageData = cleanJpegImage(body, { label: 'Photo' });
  if (!text && !imageData) throw fail(400, 'মেসেজ লিখুন অথবা ছবি পাঠান।');
  return { text, imageData };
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
  const { text, imageData } = cleanMessage(req.body);
  const { rows } = await pool.query(
    `INSERT INTO support_messages(user_id, sender, message, image_data) VALUES ($1,'user',$2,$3) RETURNING *`,
    [req.user.id, text, imageData]
  );
  // Best-effort Telegram alert so the admin notices quickly. Awaited
  // (serverless freeze would kill a fire-and-forget send); notifyAdmin
  // never throws, so it cannot fail the user's send.
  const alertBody = text
    ? text.slice(0, 300) + (imageData ? '\n📷 (photo attached)' : '')
    : '📷 Sent a photo';
  await telegram.notifyAdmin(
    `💬 <b>New support message</b>\nFrom: ${req.user.full_name} (#${req.user.user_no ?? '?'})\n${alertBody}`
  ).catch(() => {});
  res.json({ message: supportMessageView(rows[0]) });
}));

// Delete my own message (soft delete; placeholder stays in the thread).
// Only messages the user sent themselves — admin replies cannot be
// deleted from the user side.
router.delete('/my/:messageId', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE support_messages SET is_deleted=true
      WHERE id=$1 AND user_id=$2 AND sender='user' AND is_deleted=false
      RETURNING id`,
    [req.params.messageId, req.user.id]
  );
  if (!rows.length) throw fail(404, 'মেসেজটি পাওয়া যায়নি।');
  res.json({ ok: true, deleted: true });
}));

// ------------------------------------------------------------ admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// Conversation list: one row per user who has ever messaged support.
adminRouter.get('/', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id AS user_id, u.full_name, u.user_no,
            lm.message AS last_message, lm.sender AS last_sender,
            lm.created_at AS last_message_at, lm.has_image AS last_has_image,
            (SELECT COUNT(*)::int FROM support_messages sm
              WHERE sm.user_id = u.id AND sm.sender='user'
                AND sm.read_by_admin_at IS NULL) AS unread_count
       FROM users u
       JOIN LATERAL (
         SELECT message, sender, created_at,
                (image_data IS NOT NULL) AS has_image
           FROM support_messages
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
    lastMessageHasImage: r.last_has_image === true,
    unreadCount: r.unread_count,
  }));
  res.json({ conversations: list, items: list });
}));

// Support messenger list: EVERY registered user (not only those who have
// messaged), newest activity first — a user who just registered appears
// here automatically. Users who never messaged sort after active threads,
// newest registration first, so the owner can greet new users right away.
adminRouter.get('/users', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id, u.full_name, u.user_no, u.whatsapp_number, u.gmail,
            u.created_at, pr.avatar_data,
            lm.message AS last_message, lm.sender AS last_sender,
            lm.created_at AS last_message_at, lm.has_image AS last_has_image,
            (SELECT COUNT(*)::int FROM support_messages sm
              WHERE sm.user_id = u.id AND sm.sender='user'
                AND sm.read_by_admin_at IS NULL) AS unread_count
       FROM users u
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
       LEFT JOIN LATERAL (
         SELECT message, sender, created_at,
                (image_data IS NOT NULL) AS has_image
           FROM support_messages
          WHERE user_id = u.id ORDER BY created_at DESC LIMIT 1
       ) lm ON true
      ORDER BY lm.created_at DESC NULLS LAST, u.created_at DESC`
  );
  const list = rows.map((r) => ({
    id: r.id,
    name: r.full_name,
    // user_no is BIGINT: always send a JSON number (see utils.userView).
    userNo: r.user_no == null ? null : Number(r.user_no),
    whatsapp: r.whatsapp_number,
    gmail: r.gmail,
    avatarData: r.avatar_data ?? null,
    createdAt: r.created_at,
    lastMessageAt: r.last_message_at,
    // Image-only last message: preview is '' and the app renders a
    // "Sent a photo" label from lastMessageHasImage.
    lastMessagePreview: r.last_message,
    lastMessageHasImage: r.last_has_image === true,
    lastSender: r.last_sender,
    unreadCount: r.unread_count,
  }));
  res.json({ users: list, items: list });
}));

// Admin can delete any support message (either side), soft delete.
adminRouter.delete('/messages/:messageId', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE support_messages SET is_deleted=true
      WHERE id=$1 AND is_deleted=false RETURNING id, user_id, sender`,
    [req.params.messageId]
  );
  if (!rows.length) throw fail(404, 'Message not found');
  await audit(pool, req.user.id, 'admin.support_message_delete',
    'support_message', req.params.messageId, req.ip,
    { threadUserId: rows[0].user_id, sender: rows[0].sender });
  res.json({ ok: true, deleted: true });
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
  const { text, imageData } = cleanMessage(req.body);
  const user = (await pool.query('SELECT id FROM users WHERE id=$1', [req.params.userId])).rows[0];
  if (!user) throw fail(404, 'User not found');
  const { rows } = await pool.query(
    `INSERT INTO support_messages(user_id, sender, message, image_data) VALUES ($1,'admin',$2,$3) RETURNING *`,
    [req.params.userId, text, imageData]
  );
  await createNotification(pool, {
    userId: req.params.userId,
    type: 'support',
    title: 'সাপোর্ট থেকে উত্তর এসেছে',
    body: text
      ? (text.length > 120 ? `${text.slice(0, 120)}…` : text)
      : 'সাপোর্ট থেকে একটি ছবি পাঠানো হয়েছে — খুলে দেখুন।',
    data: { kind: 'support' },
  });
  await audit(pool, req.user.id, 'admin.support_reply', 'user', req.params.userId, req.ip, {});
  // Awaited FCM push: on serverless the instance may freeze after the
  // response, killing fire-and-forget sends. push.js never throws.
  await sendPushToUsers([req.params.userId], {
    title: 'সাপোর্ট / Support',
    body: text
      ? (text.length > 120 ? `${text.slice(0, 120)}…` : text)
      : 'ছবি পাঠানো হয়েছে / Photo sent',
    data: { type: 'support' },
  }).catch(() => {});
  res.json({ message: supportMessageView(rows[0]) });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
module.exports.supportMessageView = supportMessageView;
