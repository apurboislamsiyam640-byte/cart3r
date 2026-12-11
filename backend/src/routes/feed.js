'use strict';
const express = require('express');
const { pool, getSetting } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { cleanJpegImage } = require('../image');
const { sendPushToAll } = require('../services/push');

// ---------------------------------------------------------------------------
// Community Feed (Facebook-like): users post work opinions / experiences
// (text and/or one image), like and comment. Separate app section.
//   user side  — GET    /api/feed?before=<iso>&limit=20
//                POST   /api/feed                  {text?, imageData?}
//                POST   /api/feed/:id/like         (toggle)
//                GET    /api/feed/:id/comments
//                POST   /api/feed/:id/comments     {text}
//                DELETE /api/feed/:id              (own post, soft delete)
//                DELETE /api/feed/comments/:id     (own comment, soft delete)
//   admin side — GET    /api/admin/feed            (moderation list)
//                DELETE /api/admin/feed/:id
//                DELETE /api/admin/feed/comments/:id
//                (posting ban: PUT /api/admin/users/:id/posting in admin.js)
//
// Rules enforced here, server-side: feed_enabled master switch,
// users.can_post posting ban, feed_max_posts_per_day daily post limit
// (Asia/Dhaka day, 0 = unlimited). Images are base64 JPEG in the DB,
// validated exactly like banner images (see src/image.js).
// ---------------------------------------------------------------------------

const POST_TEXT_MAX = 2000;
const COMMENT_TEXT_MAX = 1000;

function authorView(r, admin = false) {
  const author = {
    id: r.author_id,
    name: r.author_name,
    // user_no is BIGINT: node-pg returns it as a string, and the app must
    // always receive a JSON number (see utils.userView for the history).
    userNo: r.author_user_no == null ? null : Number(r.author_user_no),
    avatarData: r.author_avatar_data ?? null,
  };
  if (admin) author.canPost = r.author_can_post !== false;
  return author;
}

function postView(r, admin = false) {
  return {
    id: r.id,
    text: r.text,
    imageData: r.image_data ?? null,
    createdAt: r.created_at,
    author: authorView(r, admin),
    likeCount: Number(r.like_count || 0),
    commentCount: Number(r.comment_count || 0),
    likedByMe: r.liked_by_me === true,
  };
}

function commentView(r) {
  return {
    id: r.id,
    postId: r.post_id,
    text: r.text,
    createdAt: r.created_at,
    author: authorView(r),
  };
}

// One SELECT shape for post lists (user feed, single post, admin list):
// author joined in, like/comment counts, and whether the caller liked it.
const POST_SELECT = `
  SELECT p.id, p.text, p.image_data, p.created_at,
         u.id AS author_id, u.full_name AS author_name,
         u.user_no AS author_user_no, u.can_post AS author_can_post,
         pr.avatar_data AS author_avatar_data,
         (SELECT COUNT(*)::int FROM feed_likes l WHERE l.post_id = p.id) AS like_count,
         (SELECT COUNT(*)::int FROM feed_comments c
           WHERE c.post_id = p.id AND c.is_deleted = false) AS comment_count,
         EXISTS (SELECT 1 FROM feed_likes l
                  WHERE l.post_id = p.id AND l.user_id = $1) AS liked_by_me
    FROM feed_posts p
    JOIN users u ON u.id = p.user_id
    LEFT JOIN user_profiles pr ON pr.user_id = u.id`;

async function fetchPost(postId, viewerId, admin = false) {
  const { rows } = await pool.query(
    `${POST_SELECT} WHERE p.id = $2 AND p.is_deleted = false`,
    [viewerId, postId]
  );
  return rows.length ? postView(rows[0], admin) : null;
}

async function assertFeedEnabled() {
  const enabled = await getSetting(null, 'feed_enabled', true);
  if (!(enabled === true || enabled === 'true')) {
    throw fail(403, 'ফিড এখন বন্ধ আছে। পরে আবার চেষ্টা করুন।');
  }
}

async function assertCanPost(userId) {
  const { rows } = await pool.query(
    'SELECT can_post FROM users WHERE id=$1', [userId]
  );
  if (rows.length && rows[0].can_post === false) {
    throw fail(403, 'আপনার পোস্ট করার অনুমতি বন্ধ করা হয়েছে। প্রয়োজনে সাপোর্টে যোগাযোগ করুন।');
  }
}

// Daily creation limit shared by feed posts and stories (Asia/Dhaka
// calendar day; deleted posts still count, so delete-and-repost cannot
// dodge it). feed_max_posts_per_day = 0 means unlimited.
async function assertDailyLimit(userId) {
  const maxPerDay = Number(await getSetting(null, 'feed_max_posts_per_day', 5));
  if (!Number.isFinite(maxPerDay) || maxPerDay <= 0) return;
  const { rows } = await pool.query(
    `SELECT
       (SELECT COUNT(*) FROM feed_posts
         WHERE user_id = $1
           AND created_at >= date_trunc('day', now() AT TIME ZONE 'Asia/Dhaka')
                             AT TIME ZONE 'Asia/Dhaka')
     + (SELECT COUNT(*) FROM feed_stories
         WHERE user_id = $1
           AND created_at >= date_trunc('day', now() AT TIME ZONE 'Asia/Dhaka')
                             AT TIME ZONE 'Asia/Dhaka') AS c`,
    [userId]
  );
  if (Number(rows[0].c) >= maxPerDay) {
    throw fail(429, `আজকের পোস্টের সীমা শেষ (দিনে সর্বোচ্চ ${maxPerDay}টি)। আগামীকাল আবার পোস্ট করতে পারবেন।`);
  }
}

function cleanText(value, max, label) {
  const s = String(value ?? '').trim();
  if (s.length > max) {
    throw fail(400, `${label} অনেক বড় হয়ে গেছে (সর্বোচ্চ ${max} অক্ষর)।`);
  }
  return s;
}

// ------------------------------------------------------------- user side
const router = express.Router();
router.use(requireAuth);

// Newest first, cursor pagination with ?before=<ISO timestamp of the
// oldest post the app already has>.
router.get('/', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 20, 1), 50);
  const beforeRaw = String(req.query.before || '').trim();
  let before = null;
  if (beforeRaw) {
    before = new Date(beforeRaw);
    if (Number.isNaN(before.getTime())) throw fail(400, 'Invalid before cursor');
  }
  const { rows } = await pool.query(
    `${POST_SELECT}
      WHERE p.is_deleted = false AND ($2::timestamptz IS NULL OR p.created_at < $2)
      ORDER BY p.created_at DESC, p.id DESC
      LIMIT $3`,
    [req.user.id, before, limit]
  );
  const list = rows.map((r) => postView(r));
  res.json({ posts: list, items: list });
}));

router.post('/', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  await assertCanPost(req.user.id);
  const text = cleanText((req.body || {}).text, POST_TEXT_MAX, 'পোস্টের লেখা');
  const imageData = cleanJpegImage(req.body, { label: 'Post image' });
  if (!text && !imageData) {
    throw fail(400, 'পোস্টে কিছু লিখুন অথবা একটি ছবি যোগ করুন।');
  }
  await assertDailyLimit(req.user.id);
  const { rows } = await pool.query(
    `INSERT INTO feed_posts(user_id, text, image_data) VALUES ($1,$2,$3) RETURNING id`,
    [req.user.id, text, imageData]
  );
  const post = await fetchPost(rows[0].id, req.user.id);
  // Awaited push to everyone except the author (serverless instances
  // can freeze after the response, so fire-and-forget sends get lost).
  // The setting is admin-controlled; push.js never throws.
  await (async () => {
    const enabled = await getSetting(null, 'feed_push_enabled', true);
    if (!(enabled === true || enabled === 'true')) return;
    await sendPushToAll({
      title: post && post.author && post.author.name
        ? post.author.name : 'Data entry Homework',
      body: text
        ? (text.length > 80 ? `${text.slice(0, 80)}…` : text)
        : 'নতুন পোস্ট / New post',
      data: { type: 'feed', postId: rows[0].id },
      excludeUserId: req.user.id,
    });
  })().catch(() => {});
  res.status(201).json({ post });
}));

// -------------------------------------------------------------- stories
// Facebook-style 24-hour stories. Grouped by author, own group first,
// then most recently active authors first; stories inside a group are
// oldest-first (watch order). Expired stories are never served.
router.get('/stories', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  const { rows } = await pool.query(
    `SELECT s.id, s.image_data, s.text, s.created_at, s.expires_at,
            u.id AS author_id, u.full_name, u.user_no, pr.avatar_data
       FROM feed_stories s
       JOIN users u ON u.id = s.user_id
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE s.expires_at > now()
      ORDER BY s.created_at ASC, s.id ASC`
  );
  const groups = new Map();
  for (const r of rows) {
    if (!groups.has(r.author_id)) {
      groups.set(r.author_id, {
        user: {
          id: r.author_id,
          name: r.full_name,
          // user_no is BIGINT: always a JSON number.
          userNo: r.user_no == null ? null : Number(r.user_no),
          avatarData: r.avatar_data ?? null,
        },
        stories: [],
        lastAt: r.created_at,
      });
    }
    const g = groups.get(r.author_id);
    g.stories.push({
      id: r.id, imageData: r.image_data ?? null, text: r.text,
      createdAt: r.created_at, expiresAt: r.expires_at,
    });
    g.lastAt = r.created_at;
  }
  const list = [...groups.values()]
    .sort((a, b) => {
      const aOwn = a.user.id === req.user.id ? 0 : 1;
      const bOwn = b.user.id === req.user.id ? 0 : 1;
      if (aOwn !== bOwn) return aOwn - bOwn;
      return new Date(b.lastAt) - new Date(a.lastAt);
    })
    .map(({ user, stories }) => ({ user, stories }));
  res.json({ groups: list, items: list });
}));

router.post('/stories', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  await assertCanPost(req.user.id);
  const text = cleanText((req.body || {}).text, 500, 'স্টোরির লেখা');
  const imageData = cleanJpegImage(req.body, { label: 'Story image' });
  if (!text && !imageData) {
    throw fail(400, 'স্টোরিতে একটি ছবি অথবা কিছু লেখা যোগ করুন।');
  }
  await assertDailyLimit(req.user.id);
  const { rows } = await pool.query(
    `INSERT INTO feed_stories(user_id, image_data, text, expires_at)
     VALUES ($1,$2,$3, now() + interval '24 hours')
     RETURNING id, image_data, text, created_at, expires_at`,
    [req.user.id, imageData, text]
  );
  const r = rows[0];
  res.status(201).json({
    story: {
      id: r.id, imageData: r.image_data ?? null, text: r.text,
      createdAt: r.created_at, expiresAt: r.expires_at,
    },
  });
}));

// Own story only (hard delete — stories expire on their own anyway).
router.delete('/stories/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'DELETE FROM feed_stories WHERE id=$1 AND user_id=$2 RETURNING id',
    [req.params.id, req.user.id]
  );
  if (!rows.length) throw fail(404, 'স্টোরিটি পাওয়া যায়নি।');
  res.json({ ok: true, deleted: true });
}));

// Like toggle: first tap likes, second tap un-likes.
router.post('/:id/like', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  const post = (await pool.query(
    'SELECT id FROM feed_posts WHERE id=$1 AND is_deleted=false', [req.params.id]
  )).rows[0];
  if (!post) throw fail(404, 'পোস্টটি পাওয়া যায়নি।');
  const inserted = await pool.query(
    `INSERT INTO feed_likes(post_id, user_id) VALUES ($1,$2)
     ON CONFLICT (post_id, user_id) DO NOTHING RETURNING post_id`,
    [req.params.id, req.user.id]
  );
  let liked = inserted.rows.length > 0;
  if (!liked) {
    await pool.query(
      'DELETE FROM feed_likes WHERE post_id=$1 AND user_id=$2',
      [req.params.id, req.user.id]
    );
    liked = false;
  }
  const { rows } = await pool.query(
    'SELECT COUNT(*)::int AS c FROM feed_likes WHERE post_id=$1', [req.params.id]
  );
  res.json({ liked, likeCount: rows[0].c });
}));

router.get('/:id/comments', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  const post = (await pool.query(
    'SELECT id FROM feed_posts WHERE id=$1 AND is_deleted=false', [req.params.id]
  )).rows[0];
  if (!post) throw fail(404, 'পোস্টটি পাওয়া যায়নি।');
  const { rows } = await pool.query(
    `SELECT c.id, c.post_id, c.text, c.created_at,
            u.id AS author_id, u.full_name AS author_name,
            u.user_no AS author_user_no, u.can_post AS author_can_post,
            pr.avatar_data AS author_avatar_data
       FROM feed_comments c
       JOIN users u ON u.id = c.user_id
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE c.post_id = $1 AND c.is_deleted = false
      ORDER BY c.created_at ASC, c.id ASC
      LIMIT 200`,
    [req.params.id]
  );
  const list = rows.map(commentView);
  res.json({ comments: list, items: list });
}));

router.post('/:id/comments', asyncRoute(async (req, res) => {
  await assertFeedEnabled();
  await assertCanPost(req.user.id);
  const text = cleanText((req.body || {}).text, COMMENT_TEXT_MAX, 'কমেন্ট');
  if (!text) throw fail(400, 'কমেন্টে কিছু লিখুন।');
  const post = (await pool.query(
    'SELECT id FROM feed_posts WHERE id=$1 AND is_deleted=false', [req.params.id]
  )).rows[0];
  if (!post) throw fail(404, 'পোস্টটি পাওয়া যায়নি।');
  const { rows } = await pool.query(
    `INSERT INTO feed_comments(post_id, user_id, text) VALUES ($1,$2,$3) RETURNING id`,
    [req.params.id, req.user.id, text]
  );
  const { rows: full } = await pool.query(
    `SELECT c.id, c.post_id, c.text, c.created_at,
            u.id AS author_id, u.full_name AS author_name,
            u.user_no AS author_user_no, u.can_post AS author_can_post,
            pr.avatar_data AS author_avatar_data
       FROM feed_comments c
       JOIN users u ON u.id = c.user_id
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE c.id = $1`,
    [rows[0].id]
  );
  res.status(201).json({ comment: commentView(full[0]) });
}));

// Own post only (soft delete). Someone else's post looks like "not found".
router.delete('/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE feed_posts SET is_deleted=true
      WHERE id=$1 AND user_id=$2 AND is_deleted=false RETURNING id`,
    [req.params.id, req.user.id]
  );
  if (!rows.length) throw fail(404, 'পোস্টটি পাওয়া যায়নি।');
  res.json({ ok: true, deleted: true });
}));

router.delete('/comments/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE feed_comments SET is_deleted=true
      WHERE id=$1 AND user_id=$2 AND is_deleted=false RETURNING id`,
    [req.params.id, req.user.id]
  );
  if (!rows.length) throw fail(404, 'কমেন্টটি পাওয়া যায়নি।');
  res.json({ ok: true, deleted: true });
}));

// ------------------------------------------------------------ admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// Moderation list: every live post, newest first, author posting state
// included so the admin can ban/unban right from the row.
adminRouter.get('/', asyncRoute(async (req, res) => {
  const limit = Math.min(Math.max(parseInt(req.query.limit, 10) || 100, 1), 200);
  const { rows } = await pool.query(
    `${POST_SELECT}
      WHERE p.is_deleted = false
      ORDER BY p.created_at DESC, p.id DESC
      LIMIT $2`,
    [req.user.id, limit]
  );
  const list = rows.map((r) => postView(r, true));
  res.json({ posts: list, items: list });
}));

adminRouter.delete('/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE feed_posts SET is_deleted=true
      WHERE id=$1 AND is_deleted=false RETURNING id, user_id`,
    [req.params.id]
  );
  if (!rows.length) throw fail(404, 'Post not found');
  await audit(pool, req.user.id, 'admin.feed_post_delete', 'feed_post',
    req.params.id, req.ip, { authorUserId: rows[0].user_id });
  res.json({ ok: true, deleted: true });
}));

adminRouter.delete('/comments/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE feed_comments SET is_deleted=true
      WHERE id=$1 AND is_deleted=false RETURNING id, user_id, post_id`,
    [req.params.id]
  );
  if (!rows.length) throw fail(404, 'Comment not found');
  await audit(pool, req.user.id, 'admin.feed_comment_delete', 'feed_comment',
    req.params.id, req.ip, { authorUserId: rows[0].user_id, postId: rows[0].post_id });
  res.json({ ok: true, deleted: true });
}));

adminRouter.delete('/stories/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'DELETE FROM feed_stories WHERE id=$1 RETURNING id, user_id',
    [req.params.id]
  );
  if (!rows.length) throw fail(404, 'Story not found');
  await audit(pool, req.user.id, 'admin.feed_story_delete', 'feed_story',
    req.params.id, req.ip, { authorUserId: rows[0].user_id });
  res.json({ ok: true, deleted: true });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
// Shared with routes/users.js (public profile posts) so the post shape
// and SELECT stay identical to the feed's.
module.exports.postView = postView;
module.exports.POST_SELECT = POST_SELECT;
