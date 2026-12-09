'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');

// ---------------------------------------------------------------------------
// Sliding banner / notice carousel on the Home dashboard.
//   user side  — GET    /api/banners                  (router below)
//   admin side — GET    /api/admin/banners            (adminRouter below)
//                POST   /api/admin/banners
//                DELETE /api/admin/banners/:id
//                PUT    /api/admin/banners/:id/active
// Banners are display-only: they never block the user's work. A banner is
// visible to users only while is_active AND (expires_at IS NULL OR in the
// future) — expiry is enforced here, server-side, not by the app.
// Images are base64 JPEG text in the DB (same approach as profile photos:
// the server runs on serverless, which has no durable filesystem).
// ---------------------------------------------------------------------------

const BANNER_IMAGE_MAX_BYTES = 800 * 1024;
const DEFAULT_BUTTON_TEXT = 'খুলুন';

function bannerView(b, admin = false) {
  if (!b) return null;
  const view = {
    id: b.id,
    image_data: b.image_data, text: b.text, link_url: b.link_url,
    button_text: b.button_text, expires_at: b.expires_at,
    sort_order: b.sort_order, created_at: b.created_at,
    // camelCase aliases: the Flutter app parses these keys.
    imageData: b.image_data,
    text: b.text,
    linkUrl: b.link_url,
    buttonText: b.button_text && String(b.button_text).trim() !== ''
      ? b.button_text
      : DEFAULT_BUTTON_TEXT,
    expiresAt: b.expires_at,
    sortOrder: b.sort_order,
    createdAt: b.created_at,
  };
  if (admin) {
    view.is_active = b.is_active === true;
    view.isActive = b.is_active === true;
    view.expired = b.expired === true;
  }
  return view;
}

/**
 * Validates a base64 JPEG the same way the profile-photo upload does
 * (see PUT /auth/me in routes/auth.js): strip an optional data-URI prefix,
 * strict base64, decoded-size cap, JPEG magic bytes. Returns the cleaned
 * base64 string. A banner REQUIRES an image, so empty input is a 400.
 */
function cleanBannerImage(body) {
  const raw = (body || {}).imageData !== undefined
    ? (body || {}).imageData
    : (body || {}).image_data;
  if (raw === undefined || raw === null || String(raw).trim() === '') {
    throw fail(400, 'Banner image is required');
  }
  let s = String(raw).trim();
  const dataUri = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.*)$/s);
  if (dataUri) s = dataUri[1];
  s = s.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(s) || s.length % 4 !== 0) {
    throw fail(400, 'Invalid banner image data');
  }
  const buf = Buffer.from(s, 'base64');
  if (buf.length === 0 || buf.length > BANNER_IMAGE_MAX_BYTES) {
    throw fail(400, 'Banner image is too large (max 800 KB)');
  }
  if (!(buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF)) {
    throw fail(400, 'Banner image must be a JPEG image');
  }
  return s;
}

function cleanText(value, max, label) {
  const s = String(value ?? '').trim();
  if (s.length > max) throw fail(400, `${label} is too long (max ${max} characters)`);
  return s;
}

function cleanLinkUrl(value) {
  const s = String(value ?? '').trim();
  if (s === '') return '';
  if (!/^https?:\/\//i.test(s)) {
    throw fail(400, 'Link must start with http:// or https://');
  }
  if (s.length > 2000) throw fail(400, 'Link is too long');
  return s;
}

/** durationHours > 0 → that many hours from now; null/0/absent → NULL. */
function expiryFromDuration(body) {
  const raw = (body || {}).durationHours !== undefined
    ? (body || {}).durationHours
    : (body || {}).duration_hours;
  if (raw === undefined || raw === null || raw === '') return null;
  const hours = Number(raw);
  if (!Number.isFinite(hours) || hours < 0) {
    throw fail(400, 'Duration must be a positive number of hours');
  }
  if (hours === 0) return null;
  if (hours > 24 * 365) throw fail(400, 'Duration is too long (max 1 year)');
  return new Date(Date.now() + hours * 60 * 60 * 1000);
}

// ------------------------------------------------------------- user side
const router = express.Router();

// Only banners the user may see right now: active and not yet expired.
router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT * FROM banners
      WHERE is_active = true AND (expires_at IS NULL OR expires_at > now())
      ORDER BY sort_order ASC, created_at ASC`
  );
  const list = rows.map((b) => bannerView(b));
  res.json({ banners: list, items: list });
}));

// ------------------------------------------------------------ admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// All banners (including expired / hidden), with a computed `expired` flag.
adminRouter.get('/', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT *, (expires_at IS NOT NULL AND expires_at <= now()) AS expired
       FROM banners
      ORDER BY sort_order ASC, created_at ASC`
  );
  const list = rows.map((b) => bannerView(b, true));
  res.json({ banners: list, items: list });
}));

adminRouter.post('/', asyncRoute(async (req, res) => {
  const imageData = cleanBannerImage(req.body);
  const text = cleanText((req.body || {}).text, 1000, 'Banner text');
  const linkUrl = cleanLinkUrl(
    (req.body || {}).linkUrl !== undefined ? req.body.linkUrl : (req.body || {}).link_url);
  const buttonText = cleanText(
    (req.body || {}).buttonText !== undefined ? req.body.buttonText : (req.body || {}).button_text,
    60, 'Button label');
  const expiresAt = expiryFromDuration(req.body);
  const sortRaw = Number((req.body || {}).sortOrder ?? (req.body || {}).sort_order);
  const sortOrder = Number.isFinite(sortRaw) ? Math.trunc(sortRaw) : 0;
  const { rows } = await pool.query(
    `INSERT INTO banners(image_data, text, link_url, button_text, expires_at, sort_order)
     VALUES ($1,$2,$3,$4,$5,$6) RETURNING *`,
    [imageData, text, linkUrl, buttonText, expiresAt, sortOrder]
  );
  // Audit metadata never includes the image data itself.
  await audit(pool, req.user.id, 'admin.banner_create', 'banner', rows[0].id, req.ip, {
    hasLink: linkUrl !== '', durationHours: expiresAt ? (req.body.durationHours ?? req.body.duration_hours ?? null) : null,
  });
  res.json({ banner: bannerView(rows[0], true) });
}));

adminRouter.put('/:id/active', asyncRoute(async (req, res) => {
  const isActive = (req.body || {}).isActive === true || (req.body || {}).is_active === true;
  const { rows } = await pool.query(
    `UPDATE banners SET is_active=$2 WHERE id=$1
     RETURNING *, (expires_at IS NOT NULL AND expires_at <= now()) AS expired`,
    [req.params.id, isActive]
  );
  if (!rows.length) throw fail(404, 'Banner not found');
  await audit(pool, req.user.id, 'admin.banner_set_active', 'banner', req.params.id, req.ip, { isActive });
  res.json({ banner: bannerView(rows[0], true) });
}));

adminRouter.delete('/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query('DELETE FROM banners WHERE id=$1 RETURNING id', [req.params.id]);
  if (!rows.length) throw fail(404, 'Banner not found');
  await audit(pool, req.user.id, 'admin.banner_delete', 'banner', req.params.id, req.ip, {});
  res.json({ ok: true, deleted: true });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
module.exports.bannerView = bannerView;
