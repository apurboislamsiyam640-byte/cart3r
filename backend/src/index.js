'use strict';
const express = require('express');
const cors = require('cors');
const rateLimit = require('express-rate-limit');
const config = require('./config');

const app = express();
app.set('trust proxy', 1);
app.use(cors());
// 2mb: banner images are base64 JPEG up to 800 KB decoded (~1.1 MB encoded).
app.use(express.json({ limit: '2mb' }));

app.use(rateLimit({ windowMs: 15 * 60 * 1000, max: 300, standardHeaders: true, legacyHeaders: false }));
const authLimiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 30, standardHeaders: true, legacyHeaders: false });

app.get('/health', (req, res) => res.json({ ok: true, service: 'cart3r-backend' }));

app.use('/api/auth', authLimiter, require('./routes/auth'));
app.use('/api/settings', require('./routes/settings'));
app.use('/api/wallet', require('./routes/wallet'));
app.use('/api/tasks', require('./routes/tasks'));
app.use('/api/referrals', require('./routes/referrals'));
app.use('/api/rewards', require('./routes/rewards'));
app.use('/api/withdrawals', require('./routes/withdrawals'));
app.use('/api/notifications', require('./routes/notifications'));
app.use('/api/support', require('./routes/support'));
app.use('/api/telegram', require('./routes/telegram'));
app.use('/api/banners', require('./routes/banners'));
app.use('/api/feed', require('./routes/feed'));
app.use('/api/link-cards', require('./routes/link-cards'));
app.use('/api/devices', require('./routes/devices'));
app.use('/api/live', require('./routes/live').router);
app.use('/api/dm', require('./routes/dm').router);
// Public profiles — mounted before /api/admin (specific prefix wins).
app.use('/api/users', require('./routes/users'));
// Admin support inbox — mounted before /api/admin so its specific prefix
// wins; the router applies requireAdmin itself.
app.use('/api/admin/support', require('./routes/support').adminRouter);
// Admin banners — same pattern as admin support.
app.use('/api/admin/banners', require('./routes/banners').adminRouter);
// Telegram gate admin (webhook setup) — same pattern as admin support.
app.use('/api/admin/telegram', require('./routes/telegram').adminRouter);
// Admin feed moderation + link cards — same pattern as admin support.
app.use('/api/admin/feed', require('./routes/feed').adminRouter);
app.use('/api/admin/link-cards', require('./routes/link-cards').adminRouter);
// Admin live controls (support queue, demo/group host, calls) — same pattern.
app.use('/api/admin/live', require('./routes/live').adminRouter);
// Admin direct-message moderation — same pattern, before /api/admin.
app.use('/api/admin/dm', require('./routes/dm').adminRouter);
app.use('/api/admin', require('./routes/admin'));

app.use((req, res) => res.status(404).json({ error: 'Not found' }));

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  const status = err.status || 500;
  if (status >= 500) console.error(err);
  const body = { error: status >= 500 ? 'Internal server error' : err.message };
  // Machine-readable flags some routes attach (e.g. DM/call blocking:
  // 403 {error:'Blocked', blocked:true, code:'blocked'}).
  if (status < 500 && err.blocked === true) body.blocked = true;
  if (status < 500 && err.code) body.code = String(err.code);
  res.status(status).json(body);
});

if (require.main === module) {
  app.listen(config.port, () => console.log(`CART3R backend listening on :${config.port}`));
}
module.exports = app;
