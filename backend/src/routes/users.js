'use strict';
const express = require('express');
const { pool, withTx } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { cleanJpegImage } = require('../image');
// Reuse the feed's exact post shape + SELECT (author, like/comment counts,
// likedByMe) so profile posts parse identically to feed posts in the app.
const { postView, POST_SELECT } = require('./feed');

// ---------------------------------------------------------------------------
// Public profiles (Facebook-like, v1.3.0), mounted at /api/users:
//   GET   /api/users/:id/profile  -> { profile, posts }  (latest 30 posts)
//   GET   /api/users/me/profile   -> same, for the caller (convenience alias)
//   PATCH /api/users/me/profile   { bio?, about?, coverData?, name?,
//                                   avatarData? } -> { profile }
//
// Privacy rule: only public fields are ever selected here (id, name,
// user_no, avatar, cover, bio, about, joined date, post count). Private
// contact/account columns are never selected, so they cannot leak.
// A missing or banned account answers 404 (indistinguishable).
//
// The older PUT /api/auth/me profile update keeps working unchanged;
// name/avatar rules below mirror it exactly (name 2-60 chars, avatar
// base64 JPEG <= 300 KB, empty/null clears the photo).
// ---------------------------------------------------------------------------

const BIO_MAX = 150;
const ABOUT_MAX = 1000;
const AVATAR_MAX_BYTES = 300 * 1024; // same cap as PUT /api/auth/me
const PROFILE_POSTS_LIMIT = 30;

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The ONLY shape a user is shown in from this router. */
function profileView(r, viewerId) {
  return {
    id: r.id,
    name: r.full_name,
    // user_no is BIGINT: node-pg returns a string; the app needs a number.
    userNo: r.user_no == null ? null : Number(r.user_no),
    avatarData: r.avatar_data ?? null,
    coverData: r.cover_data ?? null,
    bio: r.bio ?? '',
    about: r.about ?? '',
    isSelf: r.id === viewerId,
    joinedAt: r.created_at,
    postCount: Number(r.post_count || 0),
  };
}

async function fetchProfileRow(targetId) {
  const { rows } = await pool.query(
    `SELECT u.id, u.full_name, u.user_no, u.created_at,
            pr.avatar_data, pr.cover_data, pr.bio, pr.about,
            (SELECT COUNT(*)::int FROM feed_posts p
              WHERE p.user_id = u.id AND p.is_deleted = false) AS post_count
       FROM users u
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE u.id = $1 AND u.status <> 'banned'`,
    [targetId]
  );
  return rows[0] || null;
}

async function profileWithPosts(viewerId, targetId) {
  const row = await fetchProfileRow(targetId);
  if (!row) throw fail(404, 'Profile not found');
  // Returned regardless of the feed_enabled switch: a profile's own posts
  // stay visible on the profile even if the Feed tab is turned off.
  const { rows } = await pool.query(
    `${POST_SELECT}
      WHERE p.is_deleted = false AND p.user_id = $2
      ORDER BY p.created_at DESC, p.id DESC
      LIMIT ${PROFILE_POSTS_LIMIT}`,
    [viewerId, targetId]
  );
  return { profile: profileView(row, viewerId), posts: rows.map((r) => postView(r)) };
}

// --- PATCH field cleaners: each returns undefined = "leave unchanged",
// --- null = "clear", or the validated value. All run before any write.

function cleanOptionalText(raw, max, label) {
  if (raw === undefined) return undefined;
  if (raw === null) return null;
  if (typeof raw !== 'string') throw fail(400, `${label} must be text`);
  const s = raw.trim();
  if (s === '') return null;
  if ([...s].length > max) {
    throw fail(400, `${label} is too long (max ${max} characters)`);
  }
  return s;
}

function cleanName(b) {
  const raw = b.name !== undefined ? b.name
    : (b.fullName !== undefined ? b.fullName : b.full_name);
  if (raw === undefined) return undefined;
  if (typeof raw !== 'string') throw fail(400, 'Name must be text');
  const name = raw.trim();
  if (name.length < 2 || name.length > 60) {
    throw fail(400, 'Name must be between 2 and 60 characters');
  }
  return name;
}

// Cover photo: base64 JPEG <= 800 KB via src/image.js (magic bytes,
// strict base64, data-URI prefix stripped). null / '' clears it.
function cleanCover(b) {
  const raw = b.coverData !== undefined ? b.coverData : b.cover_data;
  if (raw === undefined) return undefined;
  if (raw === null || (typeof raw === 'string' && raw.trim() === '')) return null;
  if (typeof raw !== 'string') throw fail(400, 'Invalid cover photo data');
  return cleanJpegImage({ imageData: raw }, { label: 'Cover photo' });
}

// Avatar: mirrors PUT /api/auth/me exactly (base64 JPEG <= 300 KB,
// empty/null clears) so both profile endpoints behave the same.
function cleanAvatar(b) {
  const raw = b.avatarData !== undefined ? b.avatarData : b.avatar_data;
  if (raw === undefined) return undefined;
  if (raw === null || (typeof raw === 'string' && raw.trim() === '')) return null;
  if (typeof raw !== 'string') throw fail(400, 'Invalid profile photo data');
  let s = raw.trim();
  const dataUri = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.*)$/s);
  if (dataUri) s = dataUri[1];
  s = s.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(s) || s.length % 4 !== 0) {
    throw fail(400, 'Invalid profile photo data');
  }
  const buf = Buffer.from(s, 'base64');
  if (buf.length === 0 || buf.length > AVATAR_MAX_BYTES) {
    throw fail(400, 'Profile photo is too large (max 300 KB)');
  }
  if (!(buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF)) {
    throw fail(400, 'Profile photo must be a JPEG image');
  }
  return s;
}

const router = express.Router();
router.use(requireAuth);

// NOTE ordering: the literal /me/profile routes are registered BEFORE
// /:id/profile so "me" can never be captured as an :id.
router.get('/me/profile', asyncRoute(async (req, res) => {
  res.json(await profileWithPosts(req.user.id, req.user.id));
}));

// Own profile only — the target is always req.user.id; no id is accepted.
router.patch('/me/profile', asyncRoute(async (req, res) => {
  const b = req.body || {};
  // Validate everything first: a bad field must not leave a half-update.
  const name = cleanName(b);
  const bio = cleanOptionalText(b.bio, BIO_MAX, 'Bio');
  const about = cleanOptionalText(b.about, ABOUT_MAX, 'About');
  const coverData = cleanCover(b);
  const avatarData = cleanAvatar(b);

  const profileCols = [];
  const profileVals = [];
  const addCol = (col, value) => {
    if (value !== undefined) { profileCols.push(col); profileVals.push(value); }
  };
  addCol('bio', bio);
  addCol('about', about);
  addCol('cover_data', coverData);
  addCol('avatar_data', avatarData);

  if (name !== undefined || profileCols.length) {
    await withTx(async (client) => {
      if (name !== undefined) {
        await client.query(
          'UPDATE users SET full_name=$2, updated_at=now() WHERE id=$1',
          [req.user.id, name]
        );
      }
      if (profileCols.length) {
        const insertCols = profileCols.join(', ');
        const placeholders = profileCols.map((_, i) => `$${i + 2}`).join(', ');
        const updates = profileCols.map((c) => `${c}=EXCLUDED.${c}`).join(', ');
        await client.query(
          `INSERT INTO user_profiles(user_id, ${insertCols}) VALUES ($1, ${placeholders})
           ON CONFLICT (user_id) DO UPDATE SET ${updates}, updated_at=now()`,
          [req.user.id, ...profileVals]
        );
      }
      await audit(client, req.user.id, 'user.update_public_profile', 'user',
        req.user.id, req.ip,
        { fields: [...(name !== undefined ? ['name'] : []), ...profileCols] });
    });
  }

  const row = await fetchProfileRow(req.user.id);
  if (!row) throw fail(404, 'Profile not found');
  res.json({ profile: profileView(row, req.user.id) });
}));

router.get('/:id/profile', asyncRoute(async (req, res) => {
  const id = String(req.params.id || '');
  // Non-UUID ids are simply "not found" (also avoids a pg cast error).
  if (!UUID_RE.test(id)) throw fail(404, 'Profile not found');
  res.json(await profileWithPosts(req.user.id, id.toLowerCase()));
}));

module.exports = router;
