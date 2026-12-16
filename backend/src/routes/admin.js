'use strict';
const express = require('express');
const bcrypt = require('bcryptjs');
const { pool, withTx, getSetting, setSetting } = require('../db');
const { requireAdmin } = require('../middleware/auth');
const { fail, toPaisa, toTaka, txRef, audit, userView, pageParams, asyncRoute } = require('../utils');
const { createNotification } = require('../services/notifications');
const { sendPushToUsers, sendPushToAll } = require('../services/push');
const { normalizeHomeLayout } = require('../home-layout');
const { credit } = require('./auth');
const { taskView } = require('./tasks');
const withdrawalView = require('./withdrawals').view;

const router = express.Router();
router.use(requireAdmin); // every admin route: server-side role check

// ------------------------------------------------------------------ users
router.get('/users', asyncRoute(async (req, res) => {
  const { limit, offset } = pageParams(req);
  const q = String(req.query.q || '').trim().replace(/^#/, '');
  const { rows } = await pool.query(
    `SELECT u.*, w.available_paisa, w.total_withdrawn_paisa,
       (COALESCE(w.task_earnings_paisa,0)+COALESCE(w.referral_earnings_paisa,0)+COALESCE(w.welcome_bonus_paisa,0)) AS total_earned_paisa,
       (SELECT COUNT(*)::int FROM task_submissions ts WHERE ts.user_id=u.id AND ts.status='approved') AS approved_tasks
     FROM users u LEFT JOIN wallets w ON w.user_id=u.id
     WHERE ($3='' OR u.full_name ILIKE '%'||$3||'%' OR u.gmail ILIKE '%'||$3||'%' OR u.whatsapp_number ILIKE '%'||$3||'%' OR u.referral_code ILIKE '%'||$3||'%' OR u.user_no::text = $3)
     ORDER BY (u.last_seen_at IS NOT NULL AND u.last_seen_at > now() - interval '2 minutes') DESC, u.last_seen_at DESC NULLS LAST, u.created_at DESC LIMIT $1 OFFSET $2`, [limit, offset, q]
  );
  const list = rows.map(userView);
  const total = (await pool.query(
    `SELECT COUNT(*)::int AS c FROM users u
     WHERE ($1='' OR u.full_name ILIKE '%'||$1||'%' OR u.gmail ILIKE '%'||$1||'%' OR u.whatsapp_number ILIKE '%'||$1||'%' OR u.referral_code ILIKE '%'||$1||'%' OR u.user_no::text = $1)`, [q])).rows[0].c;
  // `items` is the list key the Flutter app's list parser reads.
  res.json({ users: list, items: list, total });
}));

router.get('/users/:id', asyncRoute(async (req, res) => {
  const user = (await pool.query(
    `SELECT u.*, w.available_paisa, w.total_withdrawn_paisa,
       (COALESCE(w.task_earnings_paisa,0)+COALESCE(w.referral_earnings_paisa,0)+COALESCE(w.welcome_bonus_paisa,0)) AS total_earned_paisa,
       (SELECT COUNT(*)::int FROM task_submissions ts WHERE ts.user_id=u.id AND ts.status='approved') AS approved_tasks
     FROM users u LEFT JOIN wallets w ON w.user_id=u.id WHERE u.id=$1`, [req.params.id])).rows[0];
  if (!user) throw fail(404, 'User not found');
  const wallet = (await pool.query('SELECT * FROM wallets WHERE user_id=$1', [req.params.id])).rows[0];
  const refs = (await pool.query('SELECT COUNT(*)::int AS c FROM referrals WHERE referrer_user_id=$1', [req.params.id])).rows[0];
  res.json({ user: userView(user), wallet: wallet || null, referral_count: refs.c });
}));

async function setUserStatus(req, status, action) {
  const { rows } = await pool.query(
    'UPDATE users SET status=$2, updated_at=now() WHERE id=$1 RETURNING *', [req.params.id, status]
  );
  if (!rows.length) throw fail(404, 'User not found');
  await audit(pool, req.user.id, action, 'user', req.params.id, req.ip, {});
  return rows[0];
}
router.post('/users/:id/ban', asyncRoute(async (req, res) => res.json({ user: userView(await setUserStatus(req, 'banned', 'admin.user_ban')) })));
router.post('/users/:id/suspend', asyncRoute(async (req, res) => res.json({ user: userView(await setUserStatus(req, 'suspended', 'admin.user_suspend')) })));
router.post('/users/:id/restore', asyncRoute(async (req, res) => res.json({ user: userView(await setUserStatus(req, 'active', 'admin.user_restore')) })));

// Permanently delete a user account (temporary/check accounts) with all
// related data. FK ON DELETE CASCADE removes wallet, transactions,
// submissions, referrals, withdrawals, notifications, feed
// posts/likes/comments/stories, support messages, DM conversations/
// messages, live sessions/calls, device tokens and profile in the same
// transaction. Admin/self can never be deleted.
router.delete('/users/:id', asyncRoute(async (req, res) => {
  if (req.params.id === req.user.id) throw fail(400, 'নিজের অ্যাকাউন্ট ডিলিট করা যাবে না / You cannot delete your own account');
  await withTx(async (client) => {
    const { rows } = await client.query('SELECT id, full_name, gmail, role FROM users WHERE id=$1 FOR UPDATE', [req.params.id]);
    if (!rows.length) throw fail(404, 'User not found');
    if (rows[0].role === 'admin') throw fail(400, 'Admin অ্যাকাউন্ট ডিলিট করা যাবে না / Admin account cannot be deleted');
    await audit(client, req.user.id, 'admin.user_delete', 'user', req.params.id, req.ip,
      { full_name: rows[0].full_name, gmail: rows[0].gmail });
    await client.query('DELETE FROM users WHERE id=$1', [req.params.id]);
  });
  res.json({ ok: true, deleted: true });
}));

// Community Feed posting ban: canPost=false blocks feed posts AND
// comments for this user (enforced in routes/feed.js); true restores.
router.put('/users/:id/posting', asyncRoute(async (req, res) => {
  const raw = (req.body || {}).canPost !== undefined
    ? (req.body || {}).canPost
    : (req.body || {}).can_post;
  if (!(typeof raw === 'boolean' || raw === 'true' || raw === 'false')) {
    throw fail(400, 'canPost must be a boolean');
  }
  const canPost = raw === true || raw === 'true';
  const { rows } = await pool.query(
    'UPDATE users SET can_post=$2, updated_at=now() WHERE id=$1 RETURNING *',
    [req.params.id, canPost]
  );
  if (!rows.length) throw fail(404, 'User not found');
  await audit(pool, req.user.id,
    canPost ? 'admin.user_posting_unban' : 'admin.user_posting_ban',
    'user', req.params.id, req.ip, { canPost });
  res.json({ ok: true, canPost, user: userView(rows[0]) });
}));

// ------------------------------------------------------------------ tasks
const TASK_CATEGORIES = [
  'data_entry', 'survey', 'video', 'app_install', 'image_tagging', 'other',
  'facebook', 'youtube', 'instagram', 'whatsapp', 'gmail',
];
const TASK_IMAGE_MAX_BYTES = 800 * 1024;

// A task image is OPTIONAL (unlike a banner image): absent/empty input
// returns null. When present it is validated exactly like a banner image:
// optional data-URI prefix, strict base64, <=800 KB decoded, JPEG magic.
function cleanTaskImage(body) {
  const raw = (body || {}).imageData !== undefined
    ? (body || {}).imageData
    : (body || {}).image_data;
  if (raw === undefined || raw === null || String(raw).trim() === '') return null;
  let s = String(raw).trim();
  const dataUri = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.*)$/s);
  if (dataUri) s = dataUri[1];
  s = s.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(s) || s.length % 4 !== 0) {
    throw fail(400, 'Invalid task image data');
  }
  const buf = Buffer.from(s, 'base64');
  if (buf.length === 0 || buf.length > TASK_IMAGE_MAX_BYTES) {
    throw fail(400, 'Task image is too large (max 800 KB)');
  }
  if (!(buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF)) {
    throw fail(400, 'Task image must be a JPEG image');
  }
  return s;
}

router.post('/tasks', asyncRoute(async (req, res) => {
  const b = req.body || {};
  // Accept the Flutter app's field names as aliases: it sends a single
  // workUrl (Sheets or Forms link), estimatedMinutes and published.
  if (b.workUrl !== undefined) {
    const url = String(b.workUrl);
    if (/forms\.gle|docs\.google\.com\/forms/.test(url)) {
      if (b.google_forms_url === undefined) b.google_forms_url = url;
    } else if (b.google_sheets_url === undefined) {
      b.google_sheets_url = url;
    }
  }
  if (b.estimatedMinutes !== undefined && b.estimated_minutes === undefined) b.estimated_minutes = b.estimatedMinutes;
  if (b.submissionInstructions !== undefined && b.submission_instructions === undefined) b.submission_instructions = b.submissionInstructions;
  if (!b.title) throw fail(400, 'title is required');
  const category = b.category || 'data_entry';
  if (!TASK_CATEGORIES.includes(category)) throw fail(400, 'Unknown task category');
  const imageData = cleanTaskImage(b);
  const defReward = Number(await getSetting(null, 'default_task_reward_paisa', 1000));
  const { rows } = await pool.query(
    `INSERT INTO tasks(title, description, category, google_sheets_url, google_forms_url, instructions,
       submission_instructions, reward_paisa, estimated_minutes, deadline, status, created_by, image_data)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13) RETURNING *`,
    [String(b.title).trim(), b.description || '', category, b.google_sheets_url || null, b.google_forms_url || null,
     b.instructions || '', b.submission_instructions || '',
     b.reward !== undefined ? toPaisa(b.reward) : defReward,
     b.estimated_minutes || null, b.deadline || null, (b.publish || b.published) ? 'published' : 'draft', req.user.id,
     imageData]
  );
  await audit(pool, req.user.id, 'admin.task_create', 'task', rows[0].id, req.ip, {});
  // The app parses this response directly as the task object.
  res.status(201).json(taskView(rows[0]));
}));

router.put('/tasks/:id', asyncRoute(async (req, res) => {
  const b = req.body || {};
  if (b.workUrl !== undefined) {
    const url = String(b.workUrl);
    if (/forms\.gle|docs\.google\.com\/forms/.test(url)) b.google_forms_url = url;
    else b.google_sheets_url = url;
  }
  if (b.estimatedMinutes !== undefined) b.estimated_minutes = b.estimatedMinutes;
  if (b.submissionInstructions !== undefined) b.submission_instructions = b.submissionInstructions;
  if (b.category !== undefined && !TASK_CATEGORIES.includes(b.category)) {
    throw fail(400, 'Unknown task category');
  }
  // image_data: key absent = keep, null/'' = clear, string = replace.
  const imageTouched = b.imageData !== undefined || b.image_data !== undefined;
  const imageData = imageTouched ? cleanTaskImage(b) : undefined;
  const { rows } = await pool.query(
    `UPDATE tasks SET
       title=COALESCE($2,title), description=COALESCE($3,description),
       google_sheets_url=COALESCE($4,google_sheets_url), google_forms_url=COALESCE($5,google_forms_url),
       instructions=COALESCE($6,instructions), submission_instructions=COALESCE($7,submission_instructions),
       reward_paisa=COALESCE($8,reward_paisa), estimated_minutes=COALESCE($9,estimated_minutes),
       deadline=COALESCE($10,deadline),
       category=COALESCE($11,category),
       image_data=CASE WHEN $12 THEN $13 ELSE image_data END,
       updated_at=now()
     WHERE id=$1 RETURNING *`,
    [req.params.id, b.title || null, b.description ?? null, b.google_sheets_url || null, b.google_forms_url || null,
     b.instructions ?? null, b.submission_instructions ?? null,
     b.reward !== undefined ? toPaisa(b.reward) : null, b.estimated_minutes || null, b.deadline || null,
     b.category || null, imageTouched, imageData ?? null]
  );
  if (!rows.length) throw fail(404, 'Task not found');
  res.json({ task: taskView(rows[0]) });
}));

router.delete('/tasks/:id', asyncRoute(async (req, res) => {
  await pool.query('DELETE FROM tasks WHERE id=$1', [req.params.id]);
  await audit(pool, req.user.id, 'admin.task_delete', 'task', req.params.id, req.ip, {});
  res.json({ ok: true });
}));

async function setTaskStatus(req, status) {
  const { rows } = await pool.query('UPDATE tasks SET status=$2, updated_at=now() WHERE id=$1 RETURNING *', [req.params.id, status]);
  if (!rows.length) throw fail(404, 'Task not found');
  return rows[0];
}
router.post('/tasks/:id/publish', asyncRoute(async (req, res) => res.json({ task: taskView(await setTaskStatus(req, 'published')) })));
router.post('/tasks/:id/unpublish', asyncRoute(async (req, res) => res.json({ task: taskView(await setTaskStatus(req, 'unpublished')) })));

router.get('/tasks', asyncRoute(async (req, res) => {
  const { rows } = await pool.query('SELECT * FROM tasks ORDER BY created_at DESC LIMIT 200');
  const list = rows.map(taskView); res.json({ tasks: list, items: list });
}));

// ------------------------------------------------------- submission review
router.get('/submissions', asyncRoute(async (req, res) => {
  const status = String(req.query.status || 'submitted');
  const { rows } = await pool.query(
    `SELECT s.*, t.title AS task_title, t.reward_paisa AS task_reward_paisa,
            u.full_name AS user_name, u.user_no AS user_no,
            u.whatsapp_number AS user_whatsapp, u.gmail AS user_gmail
     FROM task_submissions s
     JOIN tasks t ON t.id = s.task_id
     JOIN users u ON u.id = s.user_id
     WHERE s.status = $1 ORDER BY s.submitted_at ASC NULLS LAST LIMIT 200`, [status]
  );
  // Oldest first = serial review order. The admin app shows who submitted
  // (name + permanent User ID + WhatsApp) and reads lists from `items`.
  const list = rows.map((s) => ({
    ...s,
    userName: s.user_name,
    userNo: s.user_no == null ? null : Number(s.user_no),
    userWhatsapp: s.user_whatsapp,
    userGmail: s.user_gmail,
    taskTitle: s.task_title,
    taskRewardPaisa: s.task_reward_paisa,
  }));
  res.json({ submissions: list, items: list });
}));

router.post('/submissions/:id/approve', asyncRoute(async (req, res) => {
  let result;
  let pushTarget = null;
  await withTx(async (client) => {
    const sub = (await client.query('SELECT * FROM task_submissions WHERE id=$1 FOR UPDATE', [req.params.id])).rows[0];
    if (!sub) throw fail(404, 'Submission not found');
    if (sub.status !== 'submitted') throw fail(409, `Submission is already ${sub.status}`);
    const task = (await client.query('SELECT * FROM tasks WHERE id=$1', [sub.task_id])).rows[0];
    // Credit the reward atomically with the approval — approval is the only
    // path that pays a task reward, and the status guard makes it one-time.
    await credit(client, sub.user_id, 'task_reward', Number(task.reward_paisa), 'task_submission', sub.id, `Task reward: ${task.title}`);
    const upd = await client.query(
      `UPDATE task_submissions SET status='approved', reviewed_by=$2, reviewed_at=now(), review_note=$3, updated_at=now()
       WHERE id=$1 RETURNING *`, [sub.id, req.user.id, (req.body || {}).review_note || null]
    );
    await createNotification(client, { userId: sub.user_id, type: 'task_approved', title: 'Task approved', body: `Your task "${task.title}" was approved. ৳${Number(task.reward_paisa) / 100} added to your wallet.` });
    await audit(client, req.user.id, 'admin.submission_approve', 'task_submission', sub.id, req.ip, { reward: Number(task.reward_paisa) });
    result = upd.rows[0];
    pushTarget = { userId: sub.user_id, rewardPaisa: Number(task.reward_paisa) };
  });
  if (pushTarget) {
    const reward = Number(pushTarget.rewardPaisa) / 100;
    const rewardText = Number.isInteger(reward) ? String(reward) : reward.toFixed(2);
    await sendPushToUsers([pushTarget.userId], {
      title: 'কাজ অনুমোদিত / Task approved',
      body: `আপনার কাজ অনুমোদিত হয়েছে, ৳${rewardText} যোগ হয়েছে। / Your task was approved, ৳${rewardText} added.`,
      data: { type: 'task' },
    }).catch(() => {});
  }
  res.json({ submission: result });
}));

router.post('/submissions/:id/reject', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `UPDATE task_submissions SET status='rejected', reviewed_by=$2, reviewed_at=now(), review_note=$3, updated_at=now()
     WHERE id=$1 AND status='submitted' RETURNING *`,
    [req.params.id, req.user.id, (req.body || {}).review_note || null]
  );
  if (!rows.length) throw fail(409, 'Submission not found or not awaiting review');
  await createNotification(pool, { userId: rows[0].user_id, type: 'task_rejected', title: 'Task rejected', body: (req.body || {}).review_note || 'Your submission was rejected. You may start the task again.' });
  await audit(pool, req.user.id, 'admin.submission_reject', 'task_submission', req.params.id, req.ip, {});
  const reviewNote = String((req.body || {}).review_note || '').trim();
  await sendPushToUsers([rows[0].user_id], {
    title: 'কাজ প্রত্যাখ্যাত / Task rejected',
    body: reviewNote
      ? (reviewNote.length > 120 ? `${reviewNote.slice(0, 120)}…` : reviewNote)
      : 'আপনার জমা দেওয়া কাজটি প্রত্যাখ্যাত হয়েছে। আবার চেষ্টা করতে পারবেন। / Your submission was rejected. You may try again.',
    data: { type: 'task' },
  }).catch(() => {});
  res.json({ submission: rows[0] });
}));

// -------------------------------------------------------------- referrals
router.get('/referrals/pending', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT r.*,
            ru.full_name AS referrer_name, ru.user_no AS referrer_user_no,
            du.full_name AS referred_name, du.user_no AS referred_user_no,
            du.whatsapp_number AS referred_whatsapp
     FROM referrals r
     JOIN users ru ON ru.id = r.referrer_user_id
     JOIN users du ON du.id = r.referred_user_id
     WHERE r.status = 'pending' ORDER BY r.created_at ASC LIMIT 200`
  );
  const list = rows.map((r) => ({
    ...r,
    referrerName: r.referrer_name,
    referrerUserNo: r.referrer_user_no == null ? null : Number(r.referrer_user_no),
    referredName: r.referred_name,
    referredUserNo: r.referred_user_no == null ? null : Number(r.referred_user_no),
    referredWhatsapp: r.referred_whatsapp,
  }));
  res.json({ referrals: list, items: list });
}));

// Referral leaderboard: one row per user who has referred at least one
// person, busiest referrer first — the owner's "কে কয়টা রেফার করেছে" list.
router.get('/referrals/summary', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT u.id AS user_id, u.full_name AS name, u.user_no AS user_no,
            u.whatsapp_number AS whatsapp_number,
            COUNT(*)::int AS total_count,
            COUNT(*) FILTER (WHERE r.status = 'approved')::int AS approved_count,
            COUNT(*) FILTER (WHERE r.status = 'pending')::int AS pending_count,
            COUNT(*) FILTER (WHERE r.status = 'rejected')::int AS rejected_count,
            COALESCE(SUM(r.reward_paisa) FILTER (WHERE r.status = 'approved'), 0)::bigint AS earned_paisa
     FROM referrals r
     JOIN users u ON u.id = r.referrer_user_id
     GROUP BY u.id, u.full_name, u.user_no, u.whatsapp_number
     ORDER BY total_count DESC, u.user_no ASC
     LIMIT 200`
  );
  const list = rows.map((r) => ({
    ...r,
    earned_paisa: Number(r.earned_paisa),
    userId: r.user_id,
    userNo: r.user_no == null ? null : Number(r.user_no),
    whatsappNumber: r.whatsapp_number,
    totalCount: r.total_count,
    approvedCount: r.approved_count,
    pendingCount: r.pending_count,
    rejectedCount: r.rejected_count,
    earnedPaisa: Number(r.earned_paisa),
  }));
  res.json({ items: list });
}));

router.post('/referrals/:id/approve', asyncRoute(async (req, res) => {
  await withTx(async (client) => {
    const ref = (await client.query('SELECT * FROM referrals WHERE id=$1 FOR UPDATE', [req.params.id])).rows[0];
    if (!ref) throw fail(404, 'Referral not found');
    if (ref.status !== 'pending') throw fail(409, `Referral is already ${ref.status}`);
    const reward = Number(await getSetting(client, 'referral_bonus_paisa', 2000));
    await client.query("UPDATE referrals SET status='approved', reward_paisa=$2, reviewed_by=$3, reviewed_at=now() WHERE id=$1", [ref.id, reward, req.user.id]);
    await credit(client, ref.referrer_user_id, 'referral_bonus', reward, 'referral', ref.id, 'Referral bonus (approved after review)');
    await audit(client, req.user.id, 'admin.referral_approve', 'referral', ref.id, req.ip, {});
  });
  res.json({ ok: true });
}));

router.post('/referrals/:id/reject', asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    "UPDATE referrals SET status='rejected', reviewed_by=$2, reviewed_at=now() WHERE id=$1 AND status='pending' RETURNING *",
    [req.params.id, req.user.id]
  );
  if (!rows.length) throw fail(409, 'Referral not found or not pending');
  res.json({ ok: true });
}));

// ------------------------------------------------------------- withdrawals
router.get('/withdrawals', asyncRoute(async (req, res) => {
  const status = String(req.query.status || 'pending');
  const { rows } = await pool.query(
    `SELECT w.*, u.full_name AS user_full_name, u.whatsapp_number AS user_whatsapp, u.bkash_phone, u.bkash_profile_name, u.bkash_match_pin, u.nagad_phone, u.nagad_profile_name, u.nagad_match_pin FROM withdrawals w
     LEFT JOIN users u ON u.id = w.user_id
     WHERE w.status=$1 ORDER BY w.created_at ASC LIMIT 200`, [status]
  );
  // The app shows who requested each withdrawal (Withdrawal.userName) and
  // reads lists from the `items` key.
  const list = rows.map((w) => ({
    ...withdrawalView(w),
    userName: w.user_full_name || null,
    paymentPhone: w.payment_phone || null,
    paymentMatchPin: w.payment_match_pin || null,
    paymentProfileName: w.payment_profile_name || null,
    bkashPhone: w.bkash_phone || null, bkashProfileName: w.bkash_profile_name || null, bkashMatchPin: w.bkash_match_pin || null,
    nagadPhone: w.nagad_phone || null, nagadProfileName: w.nagad_profile_name || null, nagadMatchPin: w.nagad_match_pin || null,
    user: { name: w.user_full_name || null, whatsapp: w.user_whatsapp || null,
            bkashPhone: w.bkash_phone || null, bkashProfileName: w.bkash_profile_name || null, bkashMatchPin: w.bkash_match_pin || null,
            nagadPhone: w.nagad_phone || null, nagadProfileName: w.nagad_profile_name || null, nagadMatchPin: w.nagad_match_pin || null },
  }));
  res.json({ withdrawals: list, items: list });
}));

async function transitionWithdrawal(req, fromStatuses, toStatus, extra) {
  let out;
  await withTx(async (client) => {
    // Conditional UPDATE claims the row: a second pay/approve call matches
    // no row and fails with 409, so a withdrawal can never be paid twice.
    const { rows } = await client.query(
      `UPDATE withdrawals SET status=$3, reviewed_by=COALESCE(reviewed_by,$4), admin_note=COALESCE($5,admin_note),
         paid_by=$6, paid_at=$7, updated_at=now()
       WHERE id=$1 AND status = ANY($2) RETURNING *`,
      [req.params.id, fromStatuses, toStatus, req.user.id, (req.body || {}).admin_note || null,
       extra && extra.pay ? req.user.id : null, extra && extra.pay ? new Date() : null]
    );
    if (!rows.length) throw fail(409, 'Withdrawal not found or not in a state that allows this action');
    out = rows[0];
    if (extra && extra.refund) {
      const w = await client.query('UPDATE wallets SET pending_paisa=pending_paisa-$2, available_paisa=available_paisa+$2, updated_at=now() WHERE user_id=$1 RETURNING available_paisa', [out.user_id, out.amount_paisa]);
      await client.query(
        `INSERT INTO transactions(user_id, type, amount_paisa, balance_after_paisa, ref, related_type, related_id, note)
         VALUES ($1,'withdraw_refund',$2,$3,$4,'withdrawal',$5,'Withdrawal rejected — amount returned')`,
        [out.user_id, Number(out.amount_paisa), w.rows[0].available_paisa, txRef('RF'), out.id]
      );
      await createNotification(client, { userId: out.user_id, type: 'withdrawal_rejected', title: 'Withdrawal rejected', body: 'Your withdrawal was rejected and the amount was returned to your wallet.' });
    }
    if (extra && extra.pay) {
      const w = await client.query('UPDATE wallets SET pending_paisa=pending_paisa-$2, total_withdrawn_paisa=total_withdrawn_paisa+$2, updated_at=now() WHERE user_id=$1 AND pending_paisa>=$2 RETURNING available_paisa', [out.user_id, out.amount_paisa]);
      if (!w.rows.length) throw fail(409, 'Wallet pending balance is inconsistent — payment halted');
      await client.query(
        `INSERT INTO transactions(user_id, type, amount_paisa, balance_after_paisa, ref, related_type, related_id, note)
         VALUES ($1,'withdraw_paid',$2,$3,$4,'withdrawal',$5,'Withdrawal paid')`,
        [out.user_id, -Number(out.amount_paisa), w.rows[0].available_paisa, txRef('PAY'), out.id]
      );
      await createNotification(client, { userId: out.user_id, type: 'withdrawal_paid', title: 'Withdrawal paid', body: `Your withdrawal of ৳${Number(out.amount_paisa) / 100} has been paid.` });
    }
    await audit(client, req.user.id, `admin.withdraw_${toStatus}`, 'withdrawal', out.id, req.ip, {});
  });
  return out;
}
router.post('/withdrawals/:id/process', asyncRoute(async (req, res) => res.json({ withdrawal: withdrawalView(await transitionWithdrawal(req, ['pending'], 'processing')) })));
router.post('/withdrawals/:id/approve', asyncRoute(async (req, res) => res.json({ withdrawal: withdrawalView(await transitionWithdrawal(req, ['pending', 'processing'], 'approved')) })));
router.post('/withdrawals/:id/reject', asyncRoute(async (req, res) => res.json({ withdrawal: withdrawalView(await transitionWithdrawal(req, ['pending', 'processing', 'approved'], 'rejected', { refund: true })) })));
router.post('/withdrawals/:id/pay', asyncRoute(async (req, res) => res.json({ withdrawal: withdrawalView(await transitionWithdrawal(req, ['approved', 'processing'], 'paid', { pay: true })) })));

// ------------------------------------------------------------------ stats
// Dashboard counters for the app's Admin Panel home. Keys are the camelCase
// names AdminPanelScreen reads; money is in taka (it is passed through the
// app's formatTaka). pendingSubmissions / pendingWithdrawals use the same
// definitions as /admin/reports below.
router.get('/stats', asyncRoute(async (req, res) => {
  const one = async (sql) => (await pool.query(sql)).rows[0].v;
  res.json({
    totalUsers: await one('SELECT COUNT(*)::int AS v FROM users'),
    newUsers: await one('SELECT COUNT(*)::int AS v FROM users WHERE created_at >= CURRENT_DATE'),
    pendingSubmissions: await one("SELECT COUNT(*)::int AS v FROM task_submissions WHERE status='submitted'"),
    pendingWithdrawals: await one("SELECT COUNT(*)::int AS v FROM withdrawals WHERE status IN ('pending','processing','approved')"),
    totalWelcomeBonus: toTaka(await one("SELECT COALESCE(SUM(amount_paisa),0) AS v FROM transactions WHERE type='welcome_bonus'")),
    totalReferrals: await one('SELECT COUNT(*)::int AS v FROM referrals'),
  });
}));

// ---------------------------------------------------------------- reports
router.get('/reports', asyncRoute(async (req, res) => {
  const one = async (sql) => (await pool.query(sql)).rows[0].v;
  res.json({
    total_users: await one('SELECT COUNT(*)::int AS v FROM users'),
    active_users: await one("SELECT COUNT(*)::int AS v FROM users WHERE status='active'"),
    new_registrations_today: await one("SELECT COUNT(*)::int AS v FROM users WHERE created_at >= CURRENT_DATE"),
    total_welcome_bonus: toTaka(await one("SELECT COALESCE(SUM(amount_paisa),0) AS v FROM transactions WHERE type='welcome_bonus'")),
    total_referral_bonus: toTaka(await one("SELECT COALESCE(SUM(amount_paisa),0) AS v FROM transactions WHERE type='referral_bonus'")),
    total_task_rewards: toTaka(await one("SELECT COALESCE(SUM(amount_paisa),0) AS v FROM transactions WHERE type='task_reward'")),
    pending_submissions: await one("SELECT COUNT(*)::int AS v FROM task_submissions WHERE status='submitted'"),
    approved_submissions: await one("SELECT COUNT(*)::int AS v FROM task_submissions WHERE status='approved'"),
    rejected_submissions: await one("SELECT COUNT(*)::int AS v FROM task_submissions WHERE status='rejected'"),
    pending_withdrawals: await one("SELECT COUNT(*)::int AS v FROM withdrawals WHERE status IN ('pending','processing','approved')"),
    total_withdrawn: toTaka(await one("SELECT COALESCE(SUM(amount_paisa),0) AS v FROM withdrawals WHERE status='paid'")),
  });
}));

// ---------------------------------------------------------------- settings
const MONEY_SETTINGS = ['welcome_bonus_paisa', 'referral_bonus_paisa', 'default_task_reward_paisa', 'min_withdraw_paisa'];
router.get('/settings', asyncRoute(async (req, res) => {
  const { rows } = await pool.query('SELECT key, value FROM app_settings');
  const out = {};
  for (const r of rows) {
    if (r.key === 'telegram_bot_token') { out.telegram_bot_token_set = Boolean(r.value); continue; } // never expose the token
    if (r.key === 'telegram_webhook_secret') { out.telegram_webhook_secret_set = Boolean(r.value); continue; } // never expose the secret
    out[r.key] = r.value;
  }
  res.json({ settings: out });
}));

router.put('/settings', asyncRoute(async (req, res) => {
  const b = req.body || {};
  await withTx(async (client) => {
    // Money settings are accepted in taka from the admin UI and stored as paisa.
    const takaKeys = { welcome_bonus: 'welcome_bonus_paisa', referral_bonus: 'referral_bonus_paisa', default_task_reward: 'default_task_reward_paisa', min_withdraw: 'min_withdraw_paisa' };
    for (const [input, key] of Object.entries(takaKeys)) {
      if (b[input] !== undefined) await setSetting(client, key, toPaisa(b[input]), req.user.id);
    }
    for (const key of MONEY_SETTINGS) if (b[key] !== undefined) await setSetting(client, key, Number(b[key]), req.user.id);
    // Withdraw referral requirement: a plain count, stored as-is (not money).
    if (b.min_referrals_for_withdraw !== undefined) {
      const n = Number(b.min_referrals_for_withdraw);
      if (!Number.isInteger(n) || n < 0) throw fail(400, 'min_referrals_for_withdraw must be an integer >= 0');
      await setSetting(client, 'min_referrals_for_withdraw', n, req.user.id);
    }
    // Daily bonus is also accepted in taka and stored as paisa.
    if (b.daily_bonus !== undefined) await setSetting(client, 'daily_bonus_paisa', toPaisa(b.daily_bonus), req.user.id);
    if (b.daily_bonus_paisa !== undefined) await setSetting(client, 'daily_bonus_paisa', Number(b.daily_bonus_paisa), req.user.id);
    // Free-text / content settings the admin can change without an app update:
    // home banner, in-app notice, support contacts and the Coming Soon label.
    // Stored as plain strings; the public /api/settings endpoint serves them
    // to the app. Empty string = hidden / unused.
    const TEXT_SETTINGS = ['home_banner_text', 'app_notice_text', 'support_whatsapp', 'support_telegram', 'coming_soon_text', 'latest_version_name', 'update_url', 'update_message', 'telegram_channel_username', 'telegram_channel_url', 'telegram_bot_username', 'ad_direct_1_title', 'ad_direct_2_title', 'ad_direct_3_title', 'browser_title'];
    for (const key of TEXT_SETTINGS) {
      if (b[key] !== undefined) await setSetting(client, key, String(b[key]), req.user.id);
    }
    // In-app update: latest APK version code is a plain count, stored as-is.
    // The app shows its update popup when this exceeds the installed build's
    // version code (see GET /api/settings).
    if (b.latest_version_code !== undefined) {
      const n = Number(b.latest_version_code);
      if (!Number.isInteger(n) || n < 0) throw fail(400, 'latest_version_code must be an integer >= 0');
      await setSetting(client, 'latest_version_code', n, req.user.id);
    }
    // Task limit: max tasks a user may submit inside a rolling window
    // (routes/tasks.js enforces it on start/submit). Plain counts stored
    // as-is; 0 disables the limit. These numbers are admin-only — they are
    // never served by GET /api/settings and never shown in the app UI.
    for (const key of ['task_limit_count', 'task_limit_window_hours']) {
      if (b[key] !== undefined) {
        const n = Number(b[key]);
        if (!Number.isInteger(n) || n < 0) throw fail(400, `${key} must be an integer >= 0`);
        await setSetting(client, key, n, req.user.id);
      }
    }
    // Force update: when true the in-app update popup cannot be dismissed.
    // Accept a real boolean (admin UI) or a 'true'/'false' string.
    if (b.force_update !== undefined) {
      const v = b.force_update;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'force_update must be a boolean');
      await setSetting(client, 'force_update', v === true || v === 'true', req.user.id);
    }
    // App design (theme): the app ships with seven built-in designs and
    // applies whichever id is stored here — switching needs no app update.
    // Anything outside the known ids is rejected.
    if (b.app_theme !== undefined) {
      const APP_THEME_IDS = ['midnight_neon', 'royal_gold', 'emerald', 'sunset_red', 'pink_candy', 'ocean_cyan', 'violet_royal'];
      if (!APP_THEME_IDS.includes(b.app_theme)) throw fail(400, `app_theme must be one of: ${APP_THEME_IDS.join(', ')}`);
      await setSetting(client, 'app_theme', String(b.app_theme), req.user.id);
    }
    // Launcher icon: the app ships with 22 built-in icons and applies
    // whichever id is stored here — switching needs no app update.
    // Anything outside the known ids is rejected.
    if (b.app_icon !== undefined) {
      const APP_ICON_IDS = ['default', 'u_worksmart', 'u_socialpen', 'u_phonesocial', 'u_goldend', 'u_robotposter', 'u_premiumgold', 'u_bluepro', 'u_varsitypro', 'u_phonepro', 'u_crownphone', 'u_robotphone', 'm_crownd', 'm_socialring', 'm_robot', 'm_laptopd', 'm_violetroyal', 'm_emerald', 'm_sunsetred', 'm_pinkcandy', 'm_goldcoins', 'm_homeworkbook'];
      if (!APP_ICON_IDS.includes(b.app_icon)) throw fail(400, `app_icon must be one of: ${APP_ICON_IDS.join(', ')}`);
      await setSetting(client, 'app_icon', String(b.app_icon), req.user.id);
    }
    // Adsterra ads: master switch + per-page banner codes + Direct Links +
    // sponsored break. The codes are the owner's public ad snippets (they
    // render on users' phones by design); validation only guards shape:
    // codes are capped at 20000 chars and every URL must be http(s) when
    // non-empty. Titles are plain TEXT_SETTINGS above.
    if (b.ads_enabled !== undefined) {
      const v = b.ads_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'ads_enabled must be a boolean');
      await setSetting(client, 'ads_enabled', v === true || v === 'true', req.user.id);
    }
    for (const key of ['ad_banner_home_code', 'ad_banner_home2_code', 'ad_banner_tasks_code', 'ad_banner_task_details_code', 'ad_banner_wallet_code', 'ad_banner_withdraw_code', 'ad_banner_profile_code', 'ad_banner_feed_code']) {
      if (b[key] !== undefined) {
        const v = String(b[key]);
        if (v.length > 20000) throw fail(400, `${key} is too long (max 20000 characters)`);
        await setSetting(client, key, v, req.user.id);
      }
    }
    for (const key of ['ad_direct_1_url', 'ad_direct_2_url', 'ad_direct_3_url', 'ad_break_url']) {
      if (b[key] !== undefined) {
        const v = String(b[key]).trim();
        if (v !== '' && !/^https?:\/\//i.test(v)) throw fail(400, `${key} must start with http:// or https://`);
        await setSetting(client, key, v, req.user.id);
      }
    }
    if (b.ad_break_enabled !== undefined) {
      const v = b.ad_break_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'ad_break_enabled must be a boolean');
      await setSetting(client, 'ad_break_enabled', v === true || v === 'true', req.user.id);
    }
    if (b.ad_break_max_per_day !== undefined) {
      const n = Number(b.ad_break_max_per_day);
      if (!Number.isInteger(n) || n < 0 || n > 10) throw fail(400, 'ad_break_max_per_day must be an integer between 0 and 10');
      await setSetting(client, 'ad_break_max_per_day', n, req.user.id);
    }
    // Per-slot ad section switches (v1.3.6): one boolean per banner
    // slot, served as ads.sections by GET /api/settings. Default on —
    // a missing key means enabled, so only explicit values are stored.
    for (const slot of ['home', 'home2', 'tasks', 'task_details', 'wallet', 'withdraw', 'profile', 'feed']) {
      const key = `ad_section_${slot}_enabled`;
      if (b[key] !== undefined) {
        const v = b[key];
        if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, `${key} must be a boolean`);
        await setSetting(client, key, v === true || v === 'true', req.user.id);
      }
    }
    // Per-user daily ad cap, served as ads.dailyLimit (0 = unlimited).
    if (b.ad_daily_limit !== undefined) {
      const n = Number(b.ad_daily_limit);
      if (!Number.isInteger(n) || n < 0 || n > 100000) throw fail(400, 'ad_daily_limit must be an integer between 0 and 100000');
      await setSetting(client, 'ad_daily_limit', n, req.user.id);
    }
    // Browser section (v1.3.6): toggle + work-website URL (title is a
    // TEXT_SETTING above). URL must be http(s) when non-empty; no
    // credentials are ever stored for it.
    if (b.browser_enabled !== undefined) {
      const v = b.browser_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'browser_enabled must be a boolean');
      await setSetting(client, 'browser_enabled', v === true || v === 'true', req.user.id);
    }
    if (b.browser_url !== undefined) {
      const v = String(b.browser_url).trim();
      if (v !== '' && !/^https?:\/\//i.test(v)) throw fail(400, 'browser_url must start with http:// or https://');
      await setSetting(client, 'browser_url', v, req.user.id);
    }
    // Telegram join gate on/off (channel/bot names are TEXT_SETTINGS above).
    if (b.telegram_gate_enabled !== undefined) {
      const v = b.telegram_gate_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'telegram_gate_enabled must be a boolean');
      await setSetting(client, 'telegram_gate_enabled', v === true || v === 'true', req.user.id);
    }
    // Community Feed: master switch + daily post limit per user
    // (0 = unlimited), enforced server-side in routes/feed.js.
    if (b.feed_enabled !== undefined) {
      const v = b.feed_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'feed_enabled must be a boolean');
      await setSetting(client, 'feed_enabled', v === true || v === 'true', req.user.id);
    }
    if (b.feed_max_posts_per_day !== undefined) {
      const n = Number(b.feed_max_posts_per_day);
      if (!Number.isInteger(n) || n < 0 || n > 1000) throw fail(400, 'feed_max_posts_per_day must be an integer between 0 and 1000');
      await setSetting(client, 'feed_max_posts_per_day', n, req.user.id);
    }
    // Feed post push notifications to all other users (Admin on/off).
    // Admin-only setting: never served by public GET /api/settings.
    if (b.feed_push_enabled !== undefined) {
      const v = b.feed_push_enabled;
      if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, 'feed_push_enabled must be a boolean');
      await setSetting(client, 'feed_push_enabled', v === true || v === 'true', req.user.id);
    }
    // Live demo / group call announcement pushes to all users (Admin
    // on/off). Admin-only settings: never served by public GET /api/settings.
    for (const key of ['demo_push_enabled', 'group_push_enabled']) {
      if (b[key] !== undefined) {
        const v = b[key];
        if (!(typeof v === 'boolean' || v === 'true' || v === 'false')) throw fail(400, `${key} must be a boolean`);
        await setSetting(client, key, v === true || v === 'true', req.user.id);
      }
    }
    // Default app language: 'en' or 'bn' only. Applies to every user who
    // has not explicitly chosen a language in their own Settings.
    if (b.app_language !== undefined) {
      if (b.app_language !== 'en' && b.app_language !== 'bn') throw fail(400, "app_language must be 'en' or 'bn'");
      await setSetting(client, 'app_language', b.app_language, req.user.id);
    }
    // Home screen layout: an array of {id, visible} (or its JSON string).
    // Normalized before storing — unknown ids dropped, duplicates removed,
    // sections missing from the list appended as visible — so the app
    // always receives a complete layout via GET /api/settings.
    if (b.home_layout !== undefined) {
      const normalized = normalizeHomeLayout(b.home_layout);
      if (!normalized) throw fail(400, 'home_layout must be an array of {id, visible} entries');
      await setSetting(client, 'home_layout', normalized, req.user.id);
    }
    // Telegram settings are written server-side only; the token is stored in
    // app_settings on the server and never sent back out (see GET above).
    if (b.telegram_bot_token !== undefined) await setSetting(client, 'telegram_bot_token', String(b.telegram_bot_token), req.user.id);
    if (b.telegram_chat_id !== undefined) await setSetting(client, 'telegram_chat_id', String(b.telegram_chat_id), req.user.id);
    await audit(client, req.user.id, 'admin.settings_update', 'app_settings', null, req.ip, { keys: Object.keys(b) });
  });
  res.json({ ok: true });
}));

// Telegram settings as sent by the app's Telegram settings screen
// ({ botToken, chatId }). Stored in the same app_settings keys the generic
// PUT /settings writes; services/telegram.js reads them from there.
// SECURITY: the token value is never logged and never audited — only the
// key names are recorded, exactly like PUT /settings above.
router.put('/settings/telegram', asyncRoute(async (req, res) => {
  const b = req.body || {};
  await withTx(async (client) => {
    const keys = [];
    if (b.botToken !== undefined) { await setSetting(client, 'telegram_bot_token', String(b.botToken), req.user.id); keys.push('telegram_bot_token'); }
    if (b.chatId !== undefined) { await setSetting(client, 'telegram_chat_id', String(b.chatId), req.user.id); keys.push('telegram_chat_id'); }
    await audit(client, req.user.id, 'admin.telegram_settings_update', 'app_settings', null, req.ip, { keys });
  });
  res.json({ ok: true });
}));

// Admin Panel unlock gate (the app's AdminGateScreen). The caller has
// already passed requireAdmin (valid token + server-side admin role); this
// additionally verifies the admin's OWN account password against
// users.password_hash. A mismatch is an expected outcome, not an exception:
// the app branches on { verified: false } and shows its own "incorrect
// password" message, so it is returned as a 200.
router.post('/verify', asyncRoute(async (req, res) => {
  const password = String((req.body || {}).password || '');
  const verified = password.length > 0 && await bcrypt.compare(password, req.user.password_hash);
  if (verified) await audit(pool, req.user.id, 'admin.panel_verify', 'admin', req.user.id, req.ip, {});
  res.json({ verified });
}));

// Optional Admin Panel PIN (second lock inside the app; still no substitute
// for the server-side role check above).
router.post('/pin/set', asyncRoute(async (req, res) => {
  const pin = String((req.body || {}).pin || '');
  if (!/^\d{4,8}$/.test(pin)) throw fail(400, 'PIN must be 4-8 digits');
  await pool.query('UPDATE admin_users SET pin_hash=$2 WHERE user_id=$1', [req.user.id, await bcrypt.hash(pin, 12)]);
  res.json({ ok: true });
}));
router.post('/pin/verify', asyncRoute(async (req, res) => {
  const row = (await pool.query('SELECT pin_hash FROM admin_users WHERE user_id=$1', [req.user.id])).rows[0];
  if (!row || !row.pin_hash) return res.json({ pin_set: false, ok: false });
  const ok = await bcrypt.compare(String((req.body || {}).pin || ''), row.pin_hash);
  if (!ok) throw fail(401, 'Incorrect PIN');
  res.json({ pin_set: true, ok: true });
}));

// -------------------------------------------------------------- broadcast
// A broadcast is a single notifications row with user_id NULL; every user's
// inbox query (GET /api/notifications) includes those rows, so all active
// users see it. The app's announcement composer posts to /notifications;
// /notifications/broadcast is the original path — both share this handler.
async function broadcastNotification(req, res) {
  const b = req.body || {};
  if (!b.title) throw fail(400, 'title is required');
  await createNotification(pool, { userId: null, type: b.type || 'announcement', title: String(b.title), body: b.body || '' });
  await audit(pool, req.user.id, 'admin.broadcast', 'notification', null, req.ip, { title: b.title });
  await sendPushToAll({
    title: String(b.title),
    body: String(b.body || ''),
    data: { type: 'broadcast' },
  }).catch(() => {});
  res.json({ ok: true });
}
router.post('/notifications', asyncRoute(broadcastNotification));
router.post('/notifications/broadcast', asyncRoute(broadcastNotification));

router.get('/audit-logs', asyncRoute(async (req, res) => {
  const { limit, offset } = pageParams(req);
  const { rows } = await pool.query('SELECT * FROM audit_logs ORDER BY created_at DESC LIMIT $1 OFFSET $2', [limit, offset]);
  res.json({ audit_logs: rows });
}));

module.exports = router;
