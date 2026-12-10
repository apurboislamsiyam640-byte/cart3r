'use strict';
const express = require('express');
const { pool } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const { cleanJpegImage } = require('../image');

// ---------------------------------------------------------------------------
// Dashboard link cards: the owner adds a card (title + optional image +
// link) from the Admin Panel; it appears on every user's Home dashboard
// with a Start button that opens the link externally. On/off per card,
// no app update needed either way. Content only — a card can never run
// code on a user's phone, it just opens a link the user chose to tap.
//   user side  — GET    /api/link-cards            (active only, ordered)
//   admin side — GET    /api/admin/link-cards      (all cards)
//                POST   /api/admin/link-cards
//                PUT    /api/admin/link-cards/:id
//                DELETE /api/admin/link-cards/:id
// Images are base64 JPEG in the DB, validated like banner images.
// ---------------------------------------------------------------------------

function cardView(c, admin = false) {
  const view = {
    id: c.id,
    title: c.title,
    imageData: c.image_data ?? null,
    url: c.url,
    sortOrder: c.sort_order,
    createdAt: c.created_at,
  };
  if (admin) view.isActive = c.is_active === true;
  return view;
}

function cleanTitle(value) {
  const s = String(value ?? '').trim();
  if (!s) throw fail(400, 'কার্ডের শিরোনাম দিন।');
  if (s.length > 120) throw fail(400, 'শিরোনাম অনেক বড় হয়ে গেছে (সর্বোচ্চ ১২০ অক্ষর)।');
  return s;
}

function cleanUrl(value) {
  const s = String(value ?? '').trim();
  if (!/^https?:\/\//i.test(s)) {
    throw fail(400, 'লিংক http:// বা https:// দিয়ে শুরু হতে হবে।');
  }
  if (s.length > 2000) throw fail(400, 'লিংক অনেক বড় হয়ে গেছে।');
  return s;
}

function cleanSortOrder(body) {
  const raw = (body || {}).sortOrder !== undefined
    ? (body || {}).sortOrder
    : (body || {}).sort_order;
  if (raw === undefined || raw === null || raw === '') return undefined;
  const n = Number(raw);
  if (!Number.isFinite(n)) throw fail(400, 'sortOrder must be a number');
  return Math.trunc(n);
}

function cleanIsActive(body) {
  const raw = (body || {}).isActive !== undefined
    ? (body || {}).isActive
    : (body || {}).is_active;
  if (raw === undefined) return undefined;
  if (!(typeof raw === 'boolean' || raw === 'true' || raw === 'false')) {
    throw fail(400, 'isActive must be a boolean');
  }
  return raw === true || raw === 'true';
}

// ------------------------------------------------------------- user side
const router = express.Router();

// Only the cards the owner has switched on, in his chosen order.
router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT * FROM link_cards WHERE is_active = true
      ORDER BY sort_order ASC, created_at ASC`
  );
  const list = rows.map((c) => cardView(c));
  res.json({ cards: list, items: list });
}));

// ------------------------------------------------------------ admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

adminRouter.get('/', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'SELECT * FROM link_cards ORDER BY sort_order ASC, created_at ASC'
  );
  const list = rows.map((c) => cardView(c, true));
  res.json({ cards: list, items: list });
}));

adminRouter.post('/', asyncRoute(async (req, res) => {
  const b = req.body || {};
  const title = cleanTitle(b.title);
  const url = cleanUrl(b.url);
  const imageData = cleanJpegImage(b, { label: 'Card image' });
  const sortOrder = cleanSortOrder(b) ?? 0;
  const isActive = cleanIsActive(b) ?? true;
  const { rows } = await pool.query(
    `INSERT INTO link_cards(title, image_data, url, is_active, sort_order)
     VALUES ($1,$2,$3,$4,$5) RETURNING *`,
    [title, imageData, url, isActive, sortOrder]
  );
  // Audit metadata never includes the image data itself.
  await audit(pool, req.user.id, 'admin.link_card_create', 'link_card',
    rows[0].id, req.ip, { title, url, isActive });
  res.status(201).json({ card: cardView(rows[0], true) });
}));

// Partial update: absent keys keep their value; imageData null/'' clears
// the image, a string replaces it (same pattern as admin task images).
adminRouter.put('/:id', asyncRoute(async (req, res) => {
  const b = req.body || {};
  const title = b.title !== undefined ? cleanTitle(b.title) : undefined;
  const url = b.url !== undefined ? cleanUrl(b.url) : undefined;
  const imageTouched = b.imageData !== undefined || b.image_data !== undefined;
  const imageData = imageTouched
    ? cleanJpegImage(b, { label: 'Card image' })
    : undefined;
  const sortOrder = cleanSortOrder(b);
  const isActive = cleanIsActive(b);
  const { rows } = await pool.query(
    `UPDATE link_cards SET
       title=COALESCE($2,title),
       url=COALESCE($3,url),
       image_data=CASE WHEN $4 THEN $5 ELSE image_data END,
       is_active=COALESCE($6,is_active),
       sort_order=COALESCE($7,sort_order)
     WHERE id=$1 RETURNING *`,
    [req.params.id, title ?? null, url ?? null, imageTouched,
     imageData ?? null, isActive ?? null, sortOrder ?? null]
  );
  if (!rows.length) throw fail(404, 'Link card not found');
  await audit(pool, req.user.id, 'admin.link_card_update', 'link_card',
    req.params.id, req.ip, { keys: Object.keys(b) });
  res.json({ card: cardView(rows[0], true) });
}));

adminRouter.delete('/:id', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    'DELETE FROM link_cards WHERE id=$1 RETURNING id', [req.params.id]
  );
  if (!rows.length) throw fail(404, 'Link card not found');
  await audit(pool, req.user.id, 'admin.link_card_delete', 'link_card',
    req.params.id, req.ip, {});
  res.json({ ok: true, deleted: true });
}));

module.exports = router;
module.exports.adminRouter = adminRouter;
