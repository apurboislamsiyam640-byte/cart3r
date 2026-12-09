'use strict';
/**
 * CART3R first-deploy database setup — safe to run on every deploy.
 *
 * 1. Runs db/schema.sql (all CREATE TABLE IF NOT EXISTS + default settings
 *    with ON CONFLICT DO NOTHING, so re-running changes nothing).
 * 2. Adds the first Data Entry task (C4685) only if no task with that
 *    title exists yet.
 * 3. If ADMIN_EMAIL + ADMIN_PASSWORD are set, runs src/seed_admin.js
 *    (creates/promotes the admin). A failure here only warns — it must
 *    never block the deploy, e.g. when the admin already exists or the
 *    WhatsApp number was not supplied yet.
 *
 * Usage:  DATABASE_URL=... ADMIN_EMAIL=... ADMIN_PASSWORD=... node scripts/setup-db.js
 * On Render this runs as the service's preDeployCommand (see render.yaml).
 */
require('dotenv').config();
const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');
const { pool } = require('../src/db');

const FIRST_TASK_TITLE = 'ডাটা এন্ট্রি টাস্ক — C4685';

async function main() {
  if (!process.env.DATABASE_URL) {
    console.error('DATABASE_URL is not set — cannot set up the database.');
    process.exit(1);
  }

  const schemaPath = path.join(__dirname, '..', 'db', 'schema.sql');
  const schema = fs.readFileSync(schemaPath, 'utf8');
  console.log('Applying db/schema.sql ...');
  await pool.query(schema);
  console.log('Schema OK.');

  const taskFile = path.join(__dirname, '..', 'db', 'seed_first_task.sql');
  const existing = await pool.query('SELECT id FROM tasks WHERE title=$1', [FIRST_TASK_TITLE]);
  if (existing.rows.length) {
    console.log(`First task already exists (${existing.rows.length}), skipping seed.`);
  } else if (fs.existsSync(taskFile)) {
    console.log('Adding first task (C4685) ...');
    await pool.query(fs.readFileSync(taskFile, 'utf8'));
    console.log('First task added: reward ৳10, rows up to No. 40, pay only on admin approval.');
  }

  if (process.env.ADMIN_EMAIL && process.env.ADMIN_PASSWORD) {
    console.log('Seeding admin account ...');
    await new Promise((resolve) => {
      execFile('node', [path.join(__dirname, '..', 'src', 'seed_admin.js')], (err, stdout, stderr) => {
        if (stdout) process.stdout.write(stdout);
        if (err) {
          console.warn('Admin seed did not run (deploy continues):', (stderr || err.message).trim());
        }
        resolve();
      });
    });
  } else {
    console.log('ADMIN_EMAIL/ADMIN_PASSWORD not set — skipping admin seed (set them in Render env vars, then redeploy).');
  }

  await pool.end();
  console.log('Database setup done.');
}

main().catch(async (err) => {
  console.error('Database setup failed:', err.message);
  try { await pool.end(); } catch (_) { /* ignore */ }
  process.exit(1);
});
