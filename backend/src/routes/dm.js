'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { cleanJpegImage } = require('../image');
const { sendPushToUsers } = require('../services/push');

// ---------------------------------------------------------------------------
// User-to-user direct messaging + blocking (v1.3.0).
//   user side  — /api/dm[...]        (router below)
//   admin side — /api/admin/dm[...]  (adminRouter below)
//
// Privacy rule: other users are only ever exposed through safeUserView
// ({id, name, userNo, avatarData}). Private contact columns are never
// selected in this file, so they cannot leak into a response.
// Avatar lives in user_profiles.avatar_data (base64 JPEG, may be NULL).
//
// Blocking is symmetric in effect: if either side has blocked the other,
// starting a conversation, sending a message and 1:1 calls (routes/live.js)
// all answer 403 with {blocked:true, code:'blocked'} in the body.
// Existing history stays readable so users keep context.
// ---------------------------------------------------------------------------

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function requireUuid(value, label) {
  if (!UUID_RE.test(String(value || ''))) throw fail(404, `${label} not found`);
  return String(value).toLowerCase();
}

// 403 the app can distinguish from other errors (index.js error handler
// copies `blocked`/`code` into the JSON body when present).
function blockedError() {
  return Object.assign(fail(403, 'Blocked'), { blocked: true, code: 'blocked' });
}

/** The ONLY shape another user is ever shown in from this router. */
function safeUserView(r) {
  if (!r) return null;
  return {
    id: r.id,
    name: r.full_name,
    // user_no is BIGINT: node-pg returns a string; the app needs a number.
    userNo: r.user_no == null ? null : Number(r.user_no),
    avatarData: r.avatar_data ?? null,
  };
}

// Columns for a safe view of users aliased `u` (+ profile aliased `pr`).
const SAFE_USER_COLS = 'u.id, u.full_name, u.user_no, pr.avatar_data';

function messageView(m) {
  const deleted = m.is_deleted === true;
  return {
    id: m.id,
    conversationId: m.conversation_id,
    senderId: m.sender_id,
    // Soft delete: row keeps its place as a placeholder, content masked
    // (same pattern as support chat).
    text: deleted ? null : m.text,
    imageData: deleted ? null : (m.image_data ?? null),
    isDeleted: deleted,
    createdAt: m.created_at,
    readAt: m.read_at,
  };
}

// Same message rules as support chat: text 1-2000 chars and/or a base64
// JPEG photo (<=800 KB decoded, magic bytes) via ../image.
function cleanMessage(body) {
  const b = body || {};
  const rawText = b.text !== undefined ? b.text : b.message;
  const text = String(rawText || '').trim();
  if (text.length > 2000) throw fail(400, 'মেসেজ অনেক বড় (সর্বোচ্চ ২০০০ অক্ষর)');
  const imageData = cleanJpegImage(b, { label: 'Photo' });
  if (!text && !imageData) throw fail(400, 'মেসেজ লিখুন অথবা ছবি পাঠান।');
  return { text, imageData };
}

/** {blockedByMe, blockedMe} for me vs otherId. */
async function blockState(meId, otherId) {
  const { rows } = await pool.query(
    `SELECT blocker_id, blocked_id FROM user_blocks
      WHERE (blocker_id=$1 AND blocked_id=$2)
         OR (blocker_id=$2 AND blocked_id=$1)`,
    [meId, otherId]
  );
  return {
    blockedByMe: rows.some((r) => r.blocker_id === meId),
    blockedMe: rows.some((r) => r.blocked_id === meId),
  };
}

async function assertNotBlocked(meId, otherId) {
  const state = await blockState(meId, otherId);
  if (state.blockedByMe || state.blockedMe) throw blockedError();
  return state;
}

/** Target user row (id/status only) or throws 404 / banned-400. */
async function requireTargetUser(userId) {
  const { rows } = await pool.query(
    'SELECT id, status FROM users WHERE id=$1', [userId]
  );
  if (!rows.length) throw fail(404, 'User not found');
  if (rows[0].status === 'banned') throw fail(400, 'User is banned');
  return rows[0];
}

/** Safe view of one user by id, or null. */
async function fetchSafeUser(userId) {
  const { rows } = await pool.query(
    `SELECT ${SAFE_USER_COLS}
       FROM users u LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE u.id=$1`,
    [userId]
  );
  return rows.length ? safeUserView(rows[0]) : null;
}

/**
 * Conversation row + the other participant's safe view + block flags,
 * for a participant. Throws 404 (no such conversation) / 403 (not a
 * participant — contract asks for 403 here, unlike calls' 404).
 */
async function requireConversation(conversationId, meId) {
  const { rows } = await pool.query(
    `SELECT c.id, c.user_a, c.user_b, c.created_at, c.last_message_at,
            ${SAFE_USER_COLS},
            EXISTS (SELECT 1 FROM user_blocks b
                     WHERE b.blocker_id=$2 AND b.blocked_id=u.id) AS blocked_by_me,
            EXISTS (SELECT 1 FROM user_blocks b
                     WHERE b.blocker_id=u.id AND b.blocked_id=$2) AS blocked_me
       FROM direct_conversations c
       JOIN users u ON u.id = CASE WHEN c.user_a=$2 THEN c.user_b ELSE c.user_a END
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE c.id=$1`,
    [conversationId, meId]
  );
  if (!rows.length) throw fail(404, 'Conversation not found');
  const r = rows[0];
  if (r.user_a !== meId && r.user_b !== meId) throw fail(403, 'Not a participant');
  return {
    id: r.id,
    userA: r.user_a,
    userB: r.user_b,
    createdAt: r.created_at,
    lastMessageAt: r.last_message_at,
    other: safeUserView(r),
    blockedByMe: r.blocked_by_me === true,
    blockedMe: r.blocked_me === true,
  };
}

function pageLimit(req, fallback, max) {
  const n = parseInt(req.query.limit, 10);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(Math.max(n, 1), max);
}

// =============================================================== user side
const router = express.Router();
router.use(requireAuth);

// My conversation list, most recent activity first. Conversations with
// no messages yet sort after active ones, newest first.
router.get('/conversations', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT c.id, c.created_at, c.last_message_at,
            ${SAFE_USER_COLS},
            lm.text AS last_text, lm.image_data AS last_image_data,
            lm.sender_id AS last_sender_id, lm.created_at AS last_created_at,
            lm.is_deleted AS last_is_deleted,
            (SELECT COUNT(*)::int FROM direct_messages dm
              WHERE dm.conversation_id = c.id AND dm.sender_id <> $1
                AND dm.read_at IS NULL AND dm.is_deleted = false) AS unread,
            EXISTS (SELECT 1 FROM user_blocks b
                     WHERE b.blocker_id=$1 AND b.blocked_id=u.id) AS blocked_by_me,
            EXISTS (SELECT 1 FROM user_blocks b
                     WHERE b.blocker_id=u.id AND b.blocked_id=$1) AS blocked_me
       FROM direct_conversations c
       JOIN users u ON u.id = CASE WHEN c.user_a=$1 THEN c.user_b ELSE c.user_a END
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
       LEFT JOIN LATERAL (
         SELECT text, image_data, sender_id, created_at, is_deleted
           FROM direct_messages
          WHERE conversation_id = c.id
          ORDER BY created_at DESC, id DESC LIMIT 1
       ) lm ON true
      WHERE c.user_a=$1 OR c.user_b=$1
      ORDER BY c.last_message_at DESC NULLS LAST, c.created_at DESC`,
    [req.user.id]
  );
  res.json({
    conversations: rows.map((r) => {
      const deleted = r.last_is_deleted === true;
      return {
        id: r.id,
        other: safeUserView(r),
        lastMessage: r.last_created_at
          ? {
              text: deleted ? null : r.last_text,
              hasImage: !deleted && r.last_image_data != null,
              senderId: r.last_sender_id,
              createdAt: r.last_created_at,
              isDeleted: deleted,
            }
          : null,
        unread: r.unread,
        blockedByMe: r.blocked_by_me === true,
        blockedMe: r.blocked_me === true,
        updatedAt: r.last_message_at || r.created_at,
      };
    }),
  });
}));

// New-chat search: by name (substring, case-insensitive) or exact user
// number ("123" or "#123"). Empty q lists the newest users so the
// new-chat screen has something to show before typing.
router.get('/users', asyncRoute(async (req, res) => {
  const q = String(req.query.q || '').trim().slice(0, 100);
  const params = [req.user.id];
  let where = `u.id <> $1 AND u.status <> 'banned'`;
  if (q) {
    const like = `%${q.replace(/[\\%_]/g, (ch) => `\\${ch}`)}%`;
    params.push(like);
    const digits = q.replace(/^#/, '');
    if (/^\d{1,18}$/.test(digits)) {
      params.push(digits);
      where += ` AND (u.full_name ILIKE $2 OR u.user_no = $3::bigint)`;
    } else {
      where += ` AND u.full_name ILIKE $2`;
    }
  }
  const { rows } = await pool.query(
    `SELECT ${SAFE_USER_COLS}
       FROM users u LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE ${where}
      ORDER BY u.created_at DESC
      LIMIT 30`,
    params
  );
  res.json({ users: rows.map(safeUserView) });
}));

// Get-or-create the 1:1 conversation with a user. Blocked either way
// (or banned target) refuses before anything is created.
router.post('/conversations', asyncRoute(async (req, res) => {
  const userId = requireUuid((req.body || {}).userId, 'User');
  if (userId === req.user.id) throw fail(400, 'Cannot message yourself');
  await requireTargetUser(userId);
  await assertNotBlocked(req.user.id, userId);

  // Canonical pair order (uuid text order == Postgres uuid order).
  const [userA, userB] = req.user.id < userId
    ? [req.user.id, userId]
    : [userId, req.user.id];
  const inserted = await pool.query(
    `INSERT INTO direct_conversations(user_a, user_b) VALUES ($1,$2)
     ON CONFLICT (user_a, user_b) DO NOTHING
     RETURNING id, created_at, last_message_at`,
    [userA, userB]
  );
  let conv = inserted.rows[0];
  if (!conv) {
    ({ rows: [conv] } = await pool.query(
      `SELECT id, created_at, last_message_at FROM direct_conversations
        WHERE user_a=$1 AND user_b=$2`,
      [userA, userB]
    ));
  }
  res.json({
    conversation: {
      id: conv.id,
      other: await fetchSafeUser(userId),
      blockedByMe: false,
      blockedMe: false,
      createdAt: conv.created_at,
      updatedAt: conv.last_message_at || conv.created_at,
    },
  });
}));

// Message history, chronological. ?before=<ISO timestamp> pages older
// messages, ?limit= caps the page (default 50, max 100). Fetching marks
// the other side's messages read (drives their read ticks / my badge).
router.get('/conversations/:id/messages', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Conversation');
  const conv = await requireConversation(id, req.user.id);

  let before = null;
  if (req.query.before) {
    before = new Date(String(req.query.before));
    if (Number.isNaN(before.getTime())) throw fail(400, 'Invalid before timestamp');
  }
  const limit = pageLimit(req, 50, 100);
  const { rows } = await pool.query(
    `SELECT * FROM direct_messages
      WHERE conversation_id=$1 AND ($2::timestamptz IS NULL OR created_at < $2)
      ORDER BY created_at DESC, id DESC
      LIMIT $3`,
    [id, before, limit]
  );
  await pool.query(
    `UPDATE direct_messages SET read_at=now()
      WHERE conversation_id=$1 AND sender_id <> $2 AND read_at IS NULL`,
    [id, req.user.id]
  );
  res.json({
    // Fetched newest-first for paging; served oldest-first for display.
    messages: rows.reverse().map(messageView),
    other: conv.other,
    blockedByMe: conv.blockedByMe,
    blockedMe: conv.blockedMe,
  });
}));

// Send a message. Blocked either way -> 403 {blocked:true} and nothing
// is stored. Push to the receiver is AWAITED (serverless freeze would
// kill a fire-and-forget send; push.js itself never throws).
router.post('/conversations/:id/messages', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Conversation');
  const conv = await requireConversation(id, req.user.id);
  if (conv.blockedByMe || conv.blockedMe) throw blockedError();
  const { text, imageData } = cleanMessage(req.body);

  const { rows } = await pool.query(
    `INSERT INTO direct_messages(conversation_id, sender_id, text, image_data)
     VALUES ($1,$2,$3,$4) RETURNING *`,
    [id, req.user.id, text, imageData]
  );
  await pool.query(
    'UPDATE direct_conversations SET last_message_at=$2 WHERE id=$1',
    [id, rows[0].created_at]
  );
  await sendPushToUsers([conv.other.id], {
    title: req.user.full_name,
    body: text
      ? (text.length > 120 ? `${text.slice(0, 120)}…` : text)
      : '📷 Photo / ছবি পাঠানো হয়েছে',
    data: { type: 'direct_message', conversationId: id, senderId: req.user.id },
  }).catch(() => {});
  res.json({ message: messageView(rows[0]) });
}));

// Delete my own message (soft delete; placeholder stays in the thread).
router.delete('/messages/:id', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Message');
  const { rows } = await pool.query(
    `UPDATE direct_messages SET is_deleted=true
      WHERE id=$1 AND sender_id=$2 AND is_deleted=false
      RETURNING id`,
    [id, req.user.id]
  );
  if (!rows.length) throw fail(404, 'Message not found');
  res.json({ ok: true, deleted: true });
}));

// --------------------------------------------------------------- blocking
router.post('/block', asyncRoute(async (req, res) => {
  const userId = requireUuid((req.body || {}).userId, 'User');
  if (userId === req.user.id) throw fail(400, 'Cannot block yourself');
  const { rows } = await pool.query('SELECT id FROM users WHERE id=$1', [userId]);
  if (!rows.length) throw fail(404, 'User not found');
  await pool.query(
    `INSERT INTO user_blocks(blocker_id, blocked_id) VALUES ($1,$2)
     ON CONFLICT (blocker_id, blocked_id) DO NOTHING`,
    [req.user.id, userId]
  );
  res.json({ ok: true, blocked: true, userId });
}));

router.post('/unblock', asyncRoute(async (req, res) => {
  const userId = requireUuid((req.body || {}).userId, 'User');
  await pool.query(
    'DELETE FROM user_blocks WHERE blocker_id=$1 AND blocked_id=$2',
    [req.user.id, userId]
  );
  res.json({ ok: true, blocked: false, userId });
}));

router.get('/blocked', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT ${SAFE_USER_COLS}
       FROM user_blocks b
       JOIN users u ON u.id = b.blocked_id
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE b.blocker_id=$1
      ORDER BY b.created_at DESC`,
    [req.user.id]
  );
  res.json({ users: rows.map(safeUserView) });
}));

// ============================================================== admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// Every conversation, most recent activity first, with both participants
// as safe views. ?limit= (default 200, max 500) & ?offset= for paging.
adminRouter.get('/conversations', asyncRoute(async (req, res) => {
  const limit = pageLimit(req, 200, 500);
  const offset = Math.max(parseInt(req.query.offset, 10) || 0, 0);
  const { rows } = await pool.query(
    `SELECT c.id, c.created_at, c.last_message_at,
            ua.id AS a_id, ua.full_name AS a_name, ua.user_no AS a_user_no,
            pra.avatar_data AS a_avatar_data,
            ub.id AS b_id, ub.full_name AS b_name, ub.user_no AS b_user_no,
            prb.avatar_data AS b_avatar_data,
            (SELECT COUNT(*)::int FROM direct_messages dm
              WHERE dm.conversation_id = c.id) AS message_count
       FROM direct_conversations c
       JOIN users ua ON ua.id = c.user_a
       JOIN users ub ON ub.id = c.user_b
       LEFT JOIN user_profiles pra ON pra.user_id = ua.id
       LEFT JOIN user_profiles prb ON prb.user_id = ub.id
      ORDER BY c.last_message_at DESC NULLS LAST, c.created_at DESC
      LIMIT $1 OFFSET $2`,
    [limit, offset]
  );
  res.json({
    conversations: rows.map((r) => ({
      id: r.id,
      userA: safeUserView({
        id: r.a_id, full_name: r.a_name, user_no: r.a_user_no, avatar_data: r.a_avatar_data,
      }),
      userB: safeUserView({
        id: r.b_id, full_name: r.b_name, user_no: r.b_user_no, avatar_data: r.b_avatar_data,
      }),
      messageCount: r.message_count,
      createdAt: r.created_at,
      lastMessageAt: r.last_message_at,
      updatedAt: r.last_message_at || r.created_at,
    })),
  });
}));

// Full history of one conversation (moderation). Reading here does NOT
// mark anything read. Same paging as the user side.
adminRouter.get('/conversations/:id/messages', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Conversation');
  const { rows: convRows } = await pool.query(
    `SELECT c.id, c.created_at, c.last_message_at,
            ua.id AS a_id, ua.full_name AS a_name, ua.user_no AS a_user_no,
            pra.avatar_data AS a_avatar_data,
            ub.id AS b_id, ub.full_name AS b_name, ub.user_no AS b_user_no,
            prb.avatar_data AS b_avatar_data
       FROM direct_conversations c
       JOIN users ua ON ua.id = c.user_a
       JOIN users ub ON ub.id = c.user_b
       LEFT JOIN user_profiles pra ON pra.user_id = ua.id
       LEFT JOIN user_profiles prb ON prb.user_id = ub.id
      WHERE c.id=$1`,
    [id]
  );
  if (!convRows.length) throw fail(404, 'Conversation not found');
  const c = convRows[0];

  let before = null;
  if (req.query.before) {
    before = new Date(String(req.query.before));
    if (Number.isNaN(before.getTime())) throw fail(400, 'Invalid before timestamp');
  }
  const limit = pageLimit(req, 100, 500);
  const { rows } = await pool.query(
    `SELECT * FROM direct_messages
      WHERE conversation_id=$1 AND ($2::timestamptz IS NULL OR created_at < $2)
      ORDER BY created_at DESC, id DESC
      LIMIT $3`,
    [id, before, limit]
  );
  res.json({
    conversation: {
      id: c.id,
      userA: safeUserView({
        id: c.a_id, full_name: c.a_name, user_no: c.a_user_no, avatar_data: c.a_avatar_data,
      }),
      userB: safeUserView({
        id: c.b_id, full_name: c.b_name, user_no: c.b_user_no, avatar_data: c.b_avatar_data,
      }),
      createdAt: c.created_at,
      lastMessageAt: c.last_message_at,
      updatedAt: c.last_message_at || c.created_at,
    },
    messages: rows.reverse().map(messageView),
  });
}));

// Delete a whole conversation (messages cascade). Audit-logged with the
// participants and message count captured before the delete.
adminRouter.delete('/conversations/:id', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Conversation');
  const { rows } = await pool.query(
    `SELECT user_a, user_b,
            (SELECT COUNT(*)::int FROM direct_messages
              WHERE conversation_id = direct_conversations.id) AS message_count
       FROM direct_conversations WHERE id=$1`,
    [id]
  );
  if (!rows.length) throw fail(404, 'Conversation not found');
  await pool.query('DELETE FROM direct_conversations WHERE id=$1', [id]);
  await audit(pool, req.user.id, 'admin.dm_conversation_delete',
    'direct_conversation', id, req.ip, {
      userA: rows[0].user_a,
      userB: rows[0].user_b,
      messageCount: rows[0].message_count,
    });
  res.json({ ok: true, deleted: true });
}));

module.exports = { router, adminRouter };
