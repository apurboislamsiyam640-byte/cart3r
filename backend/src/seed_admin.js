'use strict';
/**
 * Create (or promote) the seed admin.
 * Usage: set ADMIN_EMAIL + ADMIN_PASSWORD (+ ADMIN_WHATSAPP_NUMBER the first
 * time) in .env, then `npm run seed:admin`.
 * The password comes from the environment at seed time only — it is never
 * hardcoded in code; only its bcrypt hash is stored.
 */
require('dotenv').config();
const bcrypt = require('bcryptjs');
const { pool, withTx } = require('./db');
const { referralCodeFor } = require('./utils');

(async () => {
  const email = (process.env.ADMIN_EMAIL || '').toLowerCase().trim();
  const password = process.env.ADMIN_PASSWORD || '';
  const whatsapp = (process.env.ADMIN_WHATSAPP_NUMBER || '').trim();
  const name = process.env.ADMIN_FULL_NAME || 'CART3R Admin';
  if (!email || !password) {
    console.error('Set ADMIN_EMAIL and ADMIN_PASSWORD in .env first (see .env.example).');
    process.exit(1);
  }
  await withTx(async (client) => {
    const existing = await client.query('SELECT * FROM users WHERE gmail=$1', [email]);
    let user = existing.rows[0];
    if (!user) {
      if (!whatsapp) { console.error('ADMIN_WHATSAPP_NUMBER is required to create a new admin account.'); process.exit(1); }
      const ins = await client.query(
        `INSERT INTO users(full_name, gmail, whatsapp_number, password_hash, role, is_verified, referral_code)
         VALUES ($1,$2,$3,$4,'admin',TRUE,$5) RETURNING *`,
        [name, email, whatsapp, await bcrypt.hash(password, 12), referralCodeFor()]
      );
      user = ins.rows[0];
      await client.query('INSERT INTO user_profiles(user_id) VALUES ($1)', [user.id]);
      await client.query('INSERT INTO wallets(user_id) VALUES ($1)', [user.id]);
    } else {
      await client.query("UPDATE users SET role='admin', password_hash=$2, failed_login_count=0, locked_until=NULL, updated_at=now() WHERE id=$1",
        [user.id, await bcrypt.hash(password, 12)]);
    }
    await client.query(
      `INSERT INTO admin_users(user_id) VALUES ($1) ON CONFLICT (user_id) DO NOTHING`, [user.id]
    );
    console.log(`Admin ready: ${email} (user id ${user.id})`);
  });
  await pool.end();
})().catch((err) => { console.error(err.message); process.exit(1); });
