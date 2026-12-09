'use strict';
const { Pool } = require('pg');
const config = require('./config');

const pool = new Pool({ connectionString: config.databaseUrl || undefined });

pool.on('error', (err) => console.error('[db] pool error', err.message));

/** Run fn inside a DB transaction; commits on success, rolls back on throw. */
async function withTx(fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    throw err;
  } finally {
    client.release();
  }
}

async function getSetting(client, key, fallback) {
  const db = client || pool;
  const { rows } = await db.query('SELECT value FROM app_settings WHERE key=$1', [key]);
  if (!rows.length) return fallback;
  return rows[0].value;
}

async function setSetting(client, key, value, updatedBy) {
  await client.query(
    `INSERT INTO app_settings(key, value, updated_by, updated_at)
     VALUES ($1,$2,$3,now())
     ON CONFLICT (key) DO UPDATE SET value=EXCLUDED.value, updated_by=EXCLUDED.updated_by, updated_at=now()`,
    [key, JSON.stringify(value), updatedBy || null]
  );
}

module.exports = { pool, withTx, getSetting, setSetting };
