'use strict';
const jwt = require('jsonwebtoken');
const config = require('../config');
const { pool } = require('../db');
const { fail } = require('../utils');

function signToken(user) {
  return jwt.sign({ sub: user.id, role: user.role }, config.jwtSecret, { expiresIn: config.jwtExpiresIn });
}

/** Requires a valid JWT AND re-checks the account in the DB (status may have changed). */
async function requireAuth(req, res, next) {
  try {
    const header = req.headers.authorization || '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;
    if (!token) throw fail(401, 'Missing token');
    const payload = jwt.verify(token, config.jwtSecret);
    const { rows } = await pool.query('SELECT * FROM users WHERE id=$1', [payload.sub]);
    if (!rows.length) throw fail(401, 'Account not found');
    if (rows[0].status === 'banned') throw fail(403, 'Account is banned');
    req.user = rows[0];
    // Online presence: throttled last_seen update (max once/minute/user).
    if (!rows[0].last_seen_at || Date.now() - new Date(rows[0].last_seen_at).getTime() > 60000) {
      pool.query('UPDATE users SET last_seen_at=now() WHERE id=$1', [rows[0].id]).catch(() => {});
    }
    next();
  } catch (err) { next(err.status ? err : fail(401, 'Invalid or expired token')); }
}

/**
 * Admin guard — SERVER-SIDE role check. The mobile app hiding the Admin
 * Panel is not security; this is. A user is an admin only if users.role =
 * 'admin' AND a row exists in admin_users.
 */
async function requireAdmin(req, res, next) {
  try {
    await requireAuth(req, res, async (err) => {
      if (err) return next(err);
      try {
        if (req.user.role !== 'admin') throw fail(403, 'Admin access required');
        const { rows } = await pool.query('SELECT user_id FROM admin_users WHERE user_id=$1', [req.user.id]);
        if (!rows.length) throw fail(403, 'Admin access required');
        next();
      } catch (e) { next(e); }
    });
  } catch (err) { next(err); }
}

module.exports = { signToken, requireAuth, requireAdmin };
