'use strict';
const express = require('express');
const { pool, withTx, getSetting } = require('../db');
const { requireAuth } = require('../middleware/auth');
const { fail, toTaka, asyncRoute } = require('../utils');
const telegram = require('../services/telegram');

const router = express.Router();

function taskView(t) {
  const workUrl = t.google_sheets_url || t.google_forms_url || '';
  const view = {
    id: t.id, title: t.title, description: t.description, category: t.category,
    google_sheets_url: t.google_sheets_url, google_forms_url: t.google_forms_url,
    instructions: t.instructions, submission_instructions: t.submission_instructions,
    reward: toTaka(t.reward_paisa), estimated_minutes: t.estimated_minutes,
    deadline: t.deadline, status: t.status, created_at: t.created_at,
    // camelCase aliases: the Flutter app's AppTask.fromJson parses these keys.
    workUrl, sheetUrl: t.google_sheets_url || '', formUrl: t.google_forms_url || '',
    submissionInstructions: t.submission_instructions || '',
    estimatedMinutes: t.estimated_minutes || 0, createdAt: t.created_at,
    imageData: t.image_data ?? null,
  };
  // Present only when the query joined the caller's own submission (list view).
  // The app calls the in-progress state 'started'; the DB calls it 'running'.
  if (t.my_status !== undefined) {
    view.myStatus = t.my_status === 'running' ? 'started' : t.my_status;
  }
  return view;
}

// ---------------------------------------------------------------------------
// Rolling-window task limit (admin-editable: task_limit_count submissions
// per task_limit_window_hours; a count of 0 turns the limit off). Counts
// the user's submissions that are 'submitted' or 'approved' with
// submitted_at inside the window. Returns null when the user may proceed,
// otherwise the exact 429 body to send. The limit numbers are deliberately
// NOT part of the message or of any app-facing payload — the app shows
// only this friendly text (no counters anywhere in the UI).
// ---------------------------------------------------------------------------
const TASK_LIMIT_MESSAGE = 'আপনার এই সময়ের টাস্ক লিমিট শেষ হয়েছে। কিছুক্ষণ অপেক্ষা করে আবার চেষ্টা করুন।';

async function taskLimitBlock(userId, db) {
  const conn = db || pool;
  const limit = Number(await getSetting(conn, 'task_limit_count', 30)) || 0;
  if (limit <= 0) return null;
  const hours = Number(await getSetting(conn, 'task_limit_window_hours', 2)) || 2;
  const { rows } = await conn.query(
    `SELECT COUNT(*)::int AS used, MIN(submitted_at) AS oldest
     FROM task_submissions
     WHERE user_id=$1 AND status IN ('submitted','approved')
       AND submitted_at > now() - ($2::int * INTERVAL '1 hour')`,
    [userId, hours]
  );
  if (rows[0].used < limit) return null;
  // Minutes until the oldest in-window submission leaves the window.
  let retryAfterMinutes = hours * 60;
  if (rows[0].oldest) {
    const freeAt = new Date(rows[0].oldest).getTime() + hours * 3600 * 1000;
    retryAfterMinutes = Math.max(1, Math.ceil((freeAt - Date.now()) / 60000));
  }
  return { message: TASK_LIMIT_MESSAGE, limitReached: true, retryAfterMinutes };
}

// List published tasks. With no category parameter this returns every
// published task of every category (the app decides which categories to
// show as "Coming Soon" — the ones with no published tasks). A category
// parameter narrows the list to that category. Any category the admin
// publishes tasks under is live: users can start and submit it.
router.get('/', requireAuth, asyncRoute(async (req, res) => {
  const category = req.query.category ? String(req.query.category) : null;
  const { rows } = category
    ? await pool.query(
        `SELECT t.*, s.status AS my_status FROM tasks t
         LEFT JOIN task_submissions s ON s.task_id = t.id AND s.user_id = $2
         WHERE t.status='published' AND t.category=$1 ORDER BY t.created_at DESC`, [category, req.user.id])
    : await pool.query(
        `SELECT t.*, s.status AS my_status FROM tasks t
         LEFT JOIN task_submissions s ON s.task_id = t.id AND s.user_id = $1
         WHERE t.status='published' ORDER BY t.created_at DESC`, [req.user.id]);
  const list = rows.map(taskView);
  // `items` is the list key the Flutter app's list parser reads.
  res.json({ coming_soon: false, category: category || 'all', tasks: list, items: list });
}));

router.get('/mine', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT s.*, t.title AS task_title, t.reward_paisa FROM task_submissions s
     JOIN tasks t ON t.id=s.task_id WHERE s.user_id=$1 ORDER BY s.updated_at DESC`, [req.user.id]
  );
  res.json({ submissions: rows.map((s) => ({
    id: s.id, task_id: s.task_id, task_title: s.task_title, reward: toTaka(s.reward_paisa),
    status: s.status, started_at: s.started_at, submitted_at: s.submitted_at,
    submission_note: s.submission_note, review_note: s.review_note,
  })) });
}));

router.get('/:id', requireAuth, asyncRoute(async (req, res) => {
  const { rows } = await pool.query("SELECT * FROM tasks WHERE id=$1 AND status='published'", [req.params.id]);
  if (!rows.length) throw fail(404, 'Task not found');
  res.json({ task: taskView(rows[0]) });
}));

router.post('/:id/start', requireAuth, asyncRoute(async (req, res) => {
  const task = (await pool.query("SELECT * FROM tasks WHERE id=$1 AND status='published'", [req.params.id])).rows[0];
  if (!task) throw fail(404, 'Task not found');
  if (task.deadline && new Date(task.deadline) < new Date()) throw fail(400, 'Task deadline has passed');
  const limitBlock = await taskLimitBlock(req.user.id);
  if (limitBlock) return res.status(429).json(limitBlock);
  const { rows } = await pool.query(
    `INSERT INTO task_submissions(task_id, user_id, status) VALUES ($1,$2,'running')
     ON CONFLICT (task_id, user_id) DO UPDATE SET status =
       CASE WHEN task_submissions.status='rejected' THEN 'running' ELSE task_submissions.status END,
       updated_at=now()
     RETURNING *`,
    [task.id, req.user.id]
  );
  res.json({ submission: rows[0], task: taskView(task) });
}));

router.post('/:id/submit', requireAuth, asyncRoute(async (req, res) => {
  const b = req.body || {};
  // Accept the Flutter app's field names as aliases.
  if (b.note !== undefined && b.submission_note === undefined) b.submission_note = b.note;
  if (b.proofUrl !== undefined && b.proof_url === undefined) b.proof_url = b.proofUrl;
  let submission;
  let limitBlock = null;
  await withTx(async (client) => {
    const { rows } = await client.query(
      "SELECT * FROM task_submissions WHERE task_id=$1 AND user_id=$2 FOR UPDATE", [req.params.id, req.user.id]
    );
    if (!rows.length || rows[0].status !== 'running') throw fail(400, 'Start the task before submitting it');
    // Limit is checked inside the transaction (row already locked) so a
    // burst of parallel submits cannot slip past the count.
    limitBlock = await taskLimitBlock(req.user.id, client);
    if (limitBlock) return; // nothing changes; the 429 is sent below
    const upd = await client.query(
      `UPDATE task_submissions SET status='submitted', submission_note=$2, proof_url=$3,
         submitted_at=now(), updated_at=now() WHERE id=$1 AND status='running' RETURNING *`,
      [rows[0].id, b.submission_note || null, b.proof_url || null]
    );
    submission = upd.rows[0];
  });
  if (limitBlock) return res.status(429).json(limitBlock);
  await telegram.notifyAdmin(telegram.events.taskSubmission(submission)).catch(() => {});
  res.json({ submission });
}));

module.exports = router;
module.exports.taskView = taskView;
