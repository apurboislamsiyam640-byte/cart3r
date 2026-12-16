'use strict';
const express = require('express');
const crypto = require('crypto');
const { pool, getSetting } = require('../db');
const { requireAuth, requireAdmin } = require('../middleware/auth');
const { fail, audit, asyncRoute } = require('../utils');
const livekit = require('../services/livekit');
const { sendPushToUsers, sendPushToAll } = require('../services/push');

// ---------------------------------------------------------------------------
// Live features on LiveKit (media) + these tables (session state):
//   live support — a user shares their screen + voice; an admin joins and
//                  watches/talks. View-only for the admin (no remote control).
//   live demo    — the admin shares their screen; every user can watch.
//   group call   — admin hosts; users listen until the admin grants speak
//                  permission (per user or everyone), revocable any time.
//   1:1 call     — any user calls any other user (audio or video);
//                  callee accepts. Blocked pairs (user_blocks, see
//                  routes/dm.js) cannot call each other: create and
//                  accept both answer 403 {blocked:true, code:'blocked'}.
//
//   user side  — GET  /api/live/status
//                POST /api/live/support/start | /support/:id/end
//                GET  /api/live/demo | /group        (subscribe-only token)
//                POST /api/live/call {userId, video}
//                GET  /api/live/call/incoming
//                GET  /api/live/call/history
//                POST /api/live/call/:id/accept|decline|end
//                GET  /api/live/call/:id
//   admin side — GET  /api/admin/live/support
//                POST /api/admin/live/support/:id/join|end
//                POST /api/admin/live/demo/start|end   GET /demo
//                POST /api/admin/live/group/start|end  GET /group
//                GET  /api/admin/live/group/participants
//                POST /api/admin/live/group/speak {userId|all, allow}
//                POST /api/admin/live/call {userId, video}
//                     (alias of POST /api/live/call, audit-logged)
//
// Tokens are minted per request with the narrowest grant for the role
// (see services/livekit.js); room names are unguessable (<kind>-<uuid>).
// When LIVEKIT_* env is missing, token endpoints answer 503 and nothing
// else breaks. Stale rows expire lazily on read (see expireStale).
// ---------------------------------------------------------------------------

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function roomName(kind) {
  return `${kind}-${crypto.randomUUID()}`;
}

function requireUuid(value, label) {
  if (!UUID_RE.test(String(value || ''))) throw fail(404, `${label} not found`);
  return String(value).toLowerCase();
}

/**
 * Lazy expiry, run before reads that depend on freshness:
 * ringing calls older than 60s are missed, support sessions older than
 * 4h and demo/group events older than 6h are ended.
 */
async function expireStale() {
  await pool.query(
    `UPDATE live_calls SET status='missed', ended_at=now()
      WHERE status='ringing' AND created_at < now() - interval '60 seconds'`
  );
  await pool.query(
    `UPDATE live_sessions SET status='ended', ended_at=now()
      WHERE status IN ('waiting','active') AND created_at < now() - interval '4 hours'`
  );
  await pool.query(
    `UPDATE live_events SET status='ended', ended_at=now()
      WHERE status='active' AND created_at < now() - interval '6 hours'`
  );
}

function sessionView(r) {
  return {
    id: r.id,
    userId: r.user_id,
    status: r.status,
    roomName: r.room_name,
    createdAt: r.created_at,
    startedAt: r.started_at,
    endedAt: r.ended_at,
  };
}

function eventView(r) {
  return {
    id: r.id,
    type: r.type,
    status: r.status,
    roomName: r.room_name,
    startedBy: r.started_by,
    createdAt: r.created_at,
    endedAt: r.ended_at,
  };
}

function callView(r) {
  return {
    id: r.id,
    status: r.status,
    video: r.video === true,
    callerId: r.caller_id,
    calleeId: r.callee_id,
    // Back-compat aliases for the pre-v1.3.0 admin->user call shape.
    userId: r.callee_id,
    adminId: r.caller_id,
    createdAt: r.created_at,
    answeredAt: r.answered_at,
    endedAt: r.ended_at,
  };
}

// 403 the app can distinguish from other errors (index.js error handler
// copies `blocked`/`code` into the JSON body when present).
function blockedError() {
  return Object.assign(fail(403, 'Blocked'), { blocked: true, code: 'blocked' });
}

/** True when either user has blocked the other (user_blocks, routes/dm.js). */
async function pairBlocked(aId, bId) {
  const { rows } = await pool.query(
    `SELECT 1 FROM user_blocks
      WHERE (blocker_id=$1 AND blocked_id=$2)
         OR (blocker_id=$2 AND blocked_id=$1)
      LIMIT 1`,
    [aId, bId]
  );
  return rows.length > 0;
}

async function activeEvent(type) {
  const { rows } = await pool.query(
    `SELECT * FROM live_events WHERE type=$1 AND status='active'
      ORDER BY created_at DESC LIMIT 1`,
    [type]
  );
  return rows[0] || null;
}

async function settingEnabled(key) {
  const v = await getSetting(null, key, true);
  return v === true || v === 'true';
}

// Push is AWAITED before responding: on Vercel serverless the instance
// may freeze once the response is sent, which silently kills
// fire-and-forget FCM sends. Failures are caught here (and inside
// push.js) so a push problem never fails the triggering request.
async function pushNow(fn) {
  try {
    await fn();
  } catch (err) {
    console.error(`[live] push failed: ${err && err.message ? err.message : 'unknown error'}`);
  }
}

function tokenFor(req, { role, room, canPublish, canSubscribe, sources }) {
  return livekit.mintToken({
    identity: req.user.id,
    name: req.user.full_name,
    role: role || (req.user.role === 'admin' ? 'admin' : 'user'),
    room,
    canPublish,
    canSubscribe,
    sources,
  });
}

// =============================================================== user side
const router = express.Router();
router.use(requireAuth);

// One poll for the app's live badges/banners: demo/group live?, a call
// ringing for me?, my open support session?
router.get('/status', asyncRoute(async (req, res) => {
  await expireStale();
  const [demo, group, incoming, support] = await Promise.all([
    activeEvent('demo'),
    activeEvent('group'),
    pool.query(
      `SELECT c.id, c.caller_id, c.video, c.created_at, u.full_name AS caller_name
         FROM live_calls c JOIN users u ON u.id = c.caller_id
        WHERE c.callee_id=$1 AND c.status='ringing'
        ORDER BY c.created_at DESC LIMIT 1`,
      [req.user.id]
    ),
    pool.query(
      `SELECT id, status FROM live_sessions
        WHERE user_id=$1 AND status IN ('waiting','active')
        ORDER BY created_at DESC LIMIT 1`,
      [req.user.id]
    ),
  ]);
  const call = incoming.rows[0];
  res.json({
    configured: livekit.isConfigured(),
    demo: { active: Boolean(demo), eventId: demo ? demo.id : null },
    group: { active: Boolean(group), eventId: group ? group.id : null },
    incomingCall: call
      ? {
          id: call.id,
          callerId: call.caller_id,
          callerName: call.caller_name,
          // Back-compat: older builds read adminName for the caller.
          adminName: call.caller_name,
          video: call.video === true,
          createdAt: call.created_at,
        }
      : null,
    support: support.rows[0]
      ? { id: support.rows[0].id, status: support.rows[0].status }
      : null,
  });
}));

// Start (or rejoin) my live-support session. Reuses the open session if
// one exists; admins are pushed only when a NEW session is created.
router.post('/support/start', asyncRoute(async (req, res) => {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  await expireStale();
  let { rows } = await pool.query(
    `SELECT * FROM live_sessions
      WHERE user_id=$1 AND status IN ('waiting','active')
      ORDER BY created_at DESC LIMIT 1`,
    [req.user.id]
  );
  let created = false;
  if (!rows.length) {
    // ON CONFLICT against the partial unique index: a double-tap race
    // inserts nothing and falls through to re-reading the winner's row.
    const inserted = await pool.query(
      `INSERT INTO live_sessions(user_id, room_name) VALUES ($1,$2)
       ON CONFLICT (user_id) WHERE status IN ('waiting','active') DO NOTHING
       RETURNING *`,
      [req.user.id, roomName('support')]
    );
    if (inserted.rows.length) {
      rows = inserted.rows;
      created = true;
    } else {
      ({ rows } = await pool.query(
        `SELECT * FROM live_sessions
          WHERE user_id=$1 AND status IN ('waiting','active')
          ORDER BY created_at DESC LIMIT 1`,
        [req.user.id]
      ));
    }
  }
  const session = rows[0];
  if (!session) throw fail(409, 'Support session changed, please retry');
  const token = await tokenFor(req, {
    room: session.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: ['microphone', 'screen_share', 'screen_share_audio'],
  });
  if (created) {
    await pushNow(async () => {
      const { rows: admins } = await pool.query('SELECT user_id FROM admin_users');
      await sendPushToUsers(admins.map((a) => a.user_id), {
        title: 'Live support request / লাইভ সাপোর্ট অনুরোধ',
        body: `${req.user.full_name} is waiting for live support / লাইভ সাপোর্টের জন্য অপেক্ষা করছে`,
        data: { type: 'live_support', sessionId: session.id },
      });
    });
  }
  res.json({ session: sessionView(session), token, url: livekit.livekitUrl() });
}));

// The session owner ends their own support session (admins use the
// admin router). Idempotent: ending an ended session still succeeds.
router.post('/support/:id/end', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Support session');
  const { rows } = await pool.query(
    `UPDATE live_sessions SET status='ended', ended_at=COALESCE(ended_at, now())
      WHERE id=$1 AND user_id=$2 RETURNING *`,
    [id, req.user.id]
  );
  if (!rows.length) throw fail(404, 'Support session not found');
  res.json({ ok: true, session: sessionView(rows[0]) });
}));

// Watch the admin's live demo / join the group call as a listener.
// Subscribe-only token; group speaking is granted later by the admin
// via POST /api/admin/live/group/speak (permission update, no rejoin).
async function joinEventAsViewer(req, res, type) {
  await expireStale();
  const event = await activeEvent(type);
  if (!event) return res.json({ active: false });
  const token = await tokenFor(req, {
    room: event.room_name,
    canPublish: false,
    canSubscribe: true,
  });
  return res.json({
    active: true,
    event: { id: event.id, createdAt: event.created_at },
    token,
    url: livekit.livekitUrl(),
  });
}

router.get('/demo', asyncRoute((req, res) => joinEventAsViewer(req, res, 'demo')));
router.get('/group', asyncRoute((req, res) => joinEventAsViewer(req, res, 'group')));

// ------------------------------------------------------------ 1:1 calls
// Shared by POST /api/live/call (any user) and its admin alias
// POST /api/admin/live/call. Any older ringing call to the callee is
// expired first (one ringing call per callee, also enforced by a
// partial unique index). Blocked pairs cannot call, either direction.
async function createCall(req, res, { auditAction = null } = {}) {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  const b = req.body || {};
  const userId = requireUuid(b.userId, 'User');
  const video = b.video === true || b.video === 'true';
  if (userId === req.user.id) throw fail(400, 'Cannot call yourself');
  const { rows: targets } = await pool.query(
    'SELECT id, status FROM users WHERE id=$1', [userId]
  );
  if (!targets.length) throw fail(404, 'User not found');
  if (targets[0].status === 'banned') throw fail(400, 'User is banned');
  if (await pairBlocked(req.user.id, userId)) throw blockedError();

  await expireStale();
  await pool.query(
    `UPDATE live_calls SET status='missed', ended_at=now()
      WHERE callee_id=$1 AND status='ringing'`,
    [userId]
  );
  let rows;
  try {
    ({ rows } = await pool.query(
      `INSERT INTO live_calls(caller_id, callee_id, room_name, video)
       VALUES ($1,$2,$3,$4) RETURNING *`,
      [req.user.id, userId, roomName('call'), video]
    ));
  } catch (err) {
    // Partial unique index: a ringing call to this user already exists.
    if (err && err.code === '23505') throw fail(409, 'User already has a ringing call');
    throw err;
  }
  const call = rows[0];
  const token = await tokenFor(req, {
    room: call.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: ['microphone', 'camera'],
  });
  if (auditAction) {
    await audit(pool, req.user.id, auditAction, 'live_call', call.id, req.ip, {
      userId, video,
    });
  }
  // Awaited: serverless freeze would kill a fire-and-forget send.
  await pushNow(() => sendPushToUsers([userId], {
    title: video ? 'Incoming video call / ভিডিও কল আসছে' : 'Incoming call / কল আসছে',
    body: `${req.user.full_name} is calling you / ${req.user.full_name} আপনাকে কল করছেন`,
    data: { type: 'call', callId: call.id, video: String(video), callerId: req.user.id },
  }));
  res.json({ call: callView(call), token, url: livekit.livekitUrl() });
}

router.post('/call', asyncRoute((req, res) => createCall(req, res)));

router.get('/call/incoming', asyncRoute(async (req, res) => {
  await expireStale();
  const { rows } = await pool.query(
    `SELECT c.*, u.full_name AS caller_name
       FROM live_calls c JOIN users u ON u.id = c.caller_id
      WHERE c.callee_id=$1 AND c.status='ringing'
      ORDER BY c.created_at DESC LIMIT 1`,
    [req.user.id]
  );
  const call = rows[0];
  res.json({
    call: call
      ? {
          ...callView(call),
          callerName: call.caller_name,
          // Back-compat: older builds read adminName for the caller.
          adminName: call.caller_name,
        }
      : null,
  });
}));

// My call history, latest 100, newest first. Registered BEFORE
// GET /call/:id below so 'history' is never read as a call id (same
// reason /call/incoming sits above it). The other party is a safe
// view only ({id,name,userNo,avatarData}); durationSec is answered
// talk time (0 when never answered; still-running calls count up to
// now). expireStale first so a stale ringing call shows as missed.
router.get('/call/history', asyncRoute(async (req, res) => {
  await expireStale();
  const { rows } = await pool.query(
    `SELECT c.id, c.caller_id, c.callee_id, c.status, c.video,
            c.created_at, c.answered_at, c.ended_at,
            u.id AS other_id, u.full_name AS other_name,
            u.user_no AS other_user_no, pr.avatar_data AS other_avatar_data
       FROM live_calls c
       JOIN users u ON u.id = CASE WHEN c.caller_id=$1
                                    THEN c.callee_id ELSE c.caller_id END
       LEFT JOIN user_profiles pr ON pr.user_id = u.id
      WHERE c.caller_id=$1 OR c.callee_id=$1
      ORDER BY c.created_at DESC, c.id DESC
      LIMIT 100`,
    [req.user.id]
  );
  res.json({
    calls: rows.map((r) => {
      const answeredAt = r.answered_at ? new Date(r.answered_at) : null;
      const endedAt = r.ended_at ? new Date(r.ended_at) : null;
      const durationSec = answeredAt
        ? Math.max(0, Math.floor(((endedAt || new Date()) - answeredAt) / 1000))
        : 0;
      return {
        id: r.id,
        other: {
          id: r.other_id,
          name: r.other_name,
          // user_no is BIGINT: node-pg returns a string; app needs a number.
          userNo: r.other_user_no == null ? null : Number(r.other_user_no),
          avatarData: r.other_avatar_data ?? null,
        },
        direction: r.caller_id === req.user.id ? 'outgoing' : 'incoming',
        video: r.video === true,
        status: r.status,
        createdAt: r.created_at,
        answeredAt: r.answered_at,
        endedAt: r.ended_at,
        durationSec,
      };
    }),
  });
}));

async function fetchCall(id) {
  const { rows } = await pool.query('SELECT * FROM live_calls WHERE id=$1', [id]);
  return rows[0] || null;
}

// Callee only. If a block was added after the call started ringing,
// accepting is refused with 403 {blocked:true} (checked atomically in
// the UPDATE so a block landing mid-request still wins).
router.post('/call/:id/accept', asyncRoute(async (req, res) => {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  const id = requireUuid(req.params.id, 'Call');
  await expireStale();
  const { rows } = await pool.query(
    `UPDATE live_calls SET status='active', answered_at=now()
      WHERE id=$1 AND callee_id=$2 AND status='ringing'
        AND NOT EXISTS (
          SELECT 1 FROM user_blocks b
           WHERE (b.blocker_id=live_calls.caller_id AND b.blocked_id=live_calls.callee_id)
              OR (b.blocker_id=live_calls.callee_id AND b.blocked_id=live_calls.caller_id)
        )
      RETURNING *`,
    [id, req.user.id]
  );
  if (!rows.length) {
    const call = await fetchCall(id);
    if (!call || call.callee_id !== req.user.id) throw fail(404, 'Call not found');
    if (call.status === 'ringing' && await pairBlocked(call.caller_id, call.callee_id)) {
      throw blockedError();
    }
    throw fail(409, `Call is ${call.status}`);
  }
  const call = rows[0];
  const token = await tokenFor(req, {
    room: call.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: ['microphone', 'camera'],
  });
  res.json({ call: callView(call), token, url: livekit.livekitUrl() });
}));

router.post('/call/:id/decline', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Call');
  await expireStale();
  const { rows } = await pool.query(
    `UPDATE live_calls SET status='declined', ended_at=now()
      WHERE id=$1 AND callee_id=$2 AND status='ringing' RETURNING *`,
    [id, req.user.id]
  );
  if (!rows.length) {
    const call = await fetchCall(id);
    if (!call || call.callee_id !== req.user.id) throw fail(404, 'Call not found');
    throw fail(409, `Call is ${call.status}`);
  }
  res.json({ ok: true, call: callView(rows[0]) });
}));

// Either party may end; already-finished calls return as-is.
router.post('/call/:id/end', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Call');
  const { rows } = await pool.query(
    `UPDATE live_calls
        SET status='ended', ended_at=COALESCE(ended_at, now())
      WHERE id=$1 AND (callee_id=$2 OR caller_id=$2)
        AND status IN ('ringing','active')
      RETURNING *`,
    [id, req.user.id]
  );
  if (rows.length) return res.json({ ok: true, call: callView(rows[0]) });
  const call = await fetchCall(id);
  if (!call || (call.callee_id !== req.user.id && call.caller_id !== req.user.id)) {
    throw fail(404, 'Call not found');
  }
  return res.json({ ok: true, call: callView(call) });
}));

router.get('/call/:id', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Call');
  await expireStale();
  const { rows } = await pool.query(
    `SELECT c.*, caller.full_name AS caller_name, callee.full_name AS callee_name
       FROM live_calls c
       JOIN users caller ON caller.id = c.caller_id
       JOIN users callee ON callee.id = c.callee_id
      WHERE c.id=$1`,
    [id]
  );
  const call = rows[0];
  if (!call || (call.callee_id !== req.user.id && call.caller_id !== req.user.id)) {
    throw fail(404, 'Call not found');
  }
  res.json({
    call: { ...callView(call), callerName: call.caller_name, calleeName: call.callee_name },
  });
}));


// ============================================================== admin side
const adminRouter = express.Router();
adminRouter.use(requireAdmin);

// Waiting + active support sessions, oldest first (queue order).
adminRouter.get('/support', asyncRoute(async (req, res) => {
  await expireStale();
  const { rows } = await pool.query(
    `SELECT s.id, s.user_id, s.status, s.created_at, s.started_at,
            u.full_name AS user_name, u.user_no
       FROM live_sessions s JOIN users u ON u.id = s.user_id
      WHERE s.status IN ('waiting','active')
      ORDER BY s.created_at ASC`
  );
  res.json({
    sessions: rows.map((r) => ({
      id: r.id,
      userId: r.user_id,
      userName: r.user_name,
      // user_no is BIGINT: node-pg returns a string; the app needs a number.
      userNo: r.user_no == null ? null : Number(r.user_no),
      status: r.status,
      createdAt: r.created_at,
      startedAt: r.started_at,
    })),
  });
}));

// Join a support session: watch the user's screen, talk by voice.
// Microphone-only publishing — the admin can never share/control here.
adminRouter.post('/support/:id/join', asyncRoute(async (req, res) => {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  const id = requireUuid(req.params.id, 'Support session');
  await expireStale();
  const { rows } = await pool.query(
    `UPDATE live_sessions
        SET status='active', started_at=COALESCE(started_at, now())
      WHERE id=$1 AND status IN ('waiting','active') RETURNING *`,
    [id]
  );
  if (!rows.length) {
    const { rows: existing } = await pool.query(
      'SELECT status FROM live_sessions WHERE id=$1', [id]
    );
    if (!existing.length) throw fail(404, 'Support session not found');
    throw fail(409, `Support session is ${existing[0].status}`);
  }
  const session = rows[0];
  const token = await tokenFor(req, {
    role: 'admin',
    room: session.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: ['microphone'],
  });
  await audit(pool, req.user.id, 'admin.live_support_join', 'live_session', session.id, req.ip, {
    userId: session.user_id,
  });
  res.json({ session: sessionView(session), token, url: livekit.livekitUrl() });
}));

adminRouter.post('/support/:id/end', asyncRoute(async (req, res) => {
  const id = requireUuid(req.params.id, 'Support session');
  const { rows } = await pool.query(
    `UPDATE live_sessions SET status='ended', ended_at=COALESCE(ended_at, now())
      WHERE id=$1 RETURNING *`,
    [id]
  );
  if (!rows.length) throw fail(404, 'Support session not found');
  await audit(pool, req.user.id, 'admin.live_support_end', 'live_session', id, req.ip, {
    userId: rows[0].user_id,
  });
  res.json({ ok: true, session: sessionView(rows[0]) });
}));

// ------------------------------------------------------- demo / group host
const EVENT_PUSH = {
  demo: {
    setting: 'demo_push_enabled',
    title: 'Live demo started / লাইভ ডেমো শুরু হয়েছে',
    body: 'Join the live demo now / এখনই লাইভ ডেমোতে যোগ দিন',
    data: { type: 'live_demo' },
    sources: ['screen_share', 'screen_share_audio', 'microphone'],
  },
  group: {
    setting: 'group_push_enabled',
    title: 'Group call started / গ্রুপ কল শুরু হয়েছে',
    body: 'Join the group call now / এখনই গ্রুপ কলে যোগ দিন',
    data: { type: 'group_call' },
    sources: ['microphone', 'camera'],
  },
};

// Start a demo/group event: any previous active event of the type is
// ended first (one active per type, also enforced by a partial unique
// index), then everyone else is pushed unless the admin turned that off.
async function startEvent(req, res, type) {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  await expireStale();
  await pool.query(
    `UPDATE live_events SET status='ended', ended_at=now()
      WHERE type=$1 AND status='active'`,
    [type]
  );
  let rows;
  try {
    ({ rows } = await pool.query(
      `INSERT INTO live_events(type, room_name, started_by) VALUES ($1,$2,$3)
       RETURNING *`,
      [type, roomName(type), req.user.id]
    ));
  } catch (err) {
    // Partial unique index: another admin started this event type first.
    if (err && err.code === '23505') throw fail(409, `A ${type} event was just started`);
    throw err;
  }
  const event = rows[0];
  const cfg = EVENT_PUSH[type];
  const token = await tokenFor(req, {
    role: 'admin',
    room: event.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: cfg.sources,
  });
  await audit(pool, req.user.id, `admin.live_${type}_start`, 'live_event', event.id, req.ip, {});
  await pushNow(async () => {
    if (!(await settingEnabled(cfg.setting))) return;
    await sendPushToAll({
      title: cfg.title,
      body: cfg.body,
      data: { ...cfg.data, eventId: event.id },
      excludeUserId: req.user.id,
    });
  });
  res.json({ event: eventView(event), token, url: livekit.livekitUrl() });
}

async function endEvent(req, res, type) {
  const { rows } = await pool.query(
    `UPDATE live_events SET status='ended', ended_at=now()
      WHERE type=$1 AND status='active' RETURNING *`,
    [type]
  );
  if (rows.length) {
    await audit(pool, req.user.id, `admin.live_${type}_end`, 'live_event', rows[0].id, req.ip, {});
  }
  res.json({ ok: true, event: rows.length ? eventView(rows[0]) : null });
}

// Current state + a fresh publish token when active, so the admin can
// rejoin after leaving the screen / restarting the app.
async function eventState(req, res, type) {
  await expireStale();
  const event = await activeEvent(type);
  if (!event) return res.json({ active: false });
  const token = await tokenFor(req, {
    role: 'admin',
    room: event.room_name,
    canPublish: true,
    canSubscribe: true,
    sources: EVENT_PUSH[type].sources,
  });
  return res.json({
    active: true,
    event: eventView(event),
    token,
    url: livekit.livekitUrl(),
  });
}

adminRouter.post('/demo/start', asyncRoute((req, res) => startEvent(req, res, 'demo')));
adminRouter.post('/demo/end', asyncRoute((req, res) => endEvent(req, res, 'demo')));
adminRouter.get('/demo', asyncRoute((req, res) => eventState(req, res, 'demo')));
adminRouter.post('/group/start', asyncRoute((req, res) => startEvent(req, res, 'group')));
adminRouter.post('/group/end', asyncRoute((req, res) => endEvent(req, res, 'group')));
adminRouter.get('/group', asyncRoute((req, res) => eventState(req, res, 'group')));

// Who is actually connected to the group room right now (LiveKit is the
// source of truth, not the DB). identity is the user's UUID.
adminRouter.get('/group/participants', asyncRoute(async (req, res) => {
  await expireStale();
  const event = await activeEvent('group');
  if (!event) return res.json({ participants: [] });
  try {
    const participants = await livekit.listParticipants(event.room_name);
    return res.json({
      participants: participants.map((p) => ({
        identity: p.identity,
        name: p.name || '',
        canPublish: Boolean(p.permission && p.permission.canPublish),
        // ParticipantInfo carries no speaking flag in this SDK version;
        // the app derives speaking from its own room events instead.
        isSpeaking: p.isSpeaking === true,
      })),
    });
  } catch (err) {
    return res.json({
      participants: [],
      error: err && err.message ? err.message : 'Live service error',
    });
  }
}));

// Grant/revoke speaking: {userId, allow} for one participant or
// {all:true, allow} for everyone connected except the admin. Revoking
// also mutes their live microphone track. Permission changes apply to
// the connected participant immediately — no rejoin needed.
adminRouter.post('/group/speak', asyncRoute(async (req, res) => {
  if (!livekit.isConfigured()) throw fail(503, 'Live service is not configured');
  const b = req.body || {};
  if (!(typeof b.allow === 'boolean' || b.allow === 'true' || b.allow === 'false')) {
    throw fail(400, 'allow must be a boolean');
  }
  const allow = b.allow === true || b.allow === 'true';
  await expireStale();
  const event = await activeEvent('group');
  if (!event) throw fail(409, 'No active group call');

  async function setSpeak(identity) {
    await livekit.updateParticipantPermission(event.room_name, identity, allow);
    if (!allow) {
      // Best-effort: permission revoke already blocks new publishing;
      // muting stops the track that is already live.
      await livekit.muteParticipantTrack(event.room_name, identity).catch(() => {});
    }
  }

  if (b.all === true) {
    const participants = await livekit.listParticipants(event.room_name);
    const targets = participants
      .map((p) => p.identity)
      .filter((identity) => identity && identity !== req.user.id);
    const results = await Promise.allSettled(targets.map(setSpeak));
    const updated = targets.filter((_, i) => results[i].status === 'fulfilled');
    const failed = targets.filter((_, i) => results[i].status === 'rejected');
    await audit(pool, req.user.id, 'admin.live_group_speak', 'live_event', event.id, req.ip, {
      all: true, allow, updated: updated.length, failed: failed.length,
    });
    return res.json({ ok: true, allow, updated, failed });
  }

  const userId = requireUuid(b.userId, 'User');
  if (userId === req.user.id) throw fail(400, 'Cannot change your own speak permission');
  try {
    await setSpeak(userId);
  } catch (err) {
    if (err && err.status === 503) throw err;
    throw fail(404, 'Participant is not in the group call');
  }
  await audit(pool, req.user.id, 'admin.live_group_speak', 'live_event', event.id, req.ip, {
    userId, allow,
  });
  return res.json({ ok: true, allow, updated: [userId], failed: [] });
}));

// ------------------------------------------------------------ 1:1 calls
// Admin calling a user: alias of POST /api/live/call with the same
// behavior/response, plus the audit log entry the admin path always had.
adminRouter.post('/call', asyncRoute((req, res) =>
  createCall(req, res, { auditAction: 'admin.live_call_create' })));

module.exports = { router, adminRouter };
