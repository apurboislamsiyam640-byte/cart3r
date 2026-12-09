'use strict';
require('dotenv').config();

const config = {
  port: Number(process.env.PORT || 4000),
  nodeEnv: process.env.NODE_ENV || 'development',
  databaseUrl: process.env.DATABASE_URL || '',
  jwtSecret: process.env.JWT_SECRET || '',
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '30d',
  appPublicUrl: (process.env.APP_PUBLIC_URL || 'http://localhost:4000').replace(/\/$/, ''),
  adminEmail: (process.env.ADMIN_EMAIL || '').toLowerCase().trim(),
  telegramBotTokenEnv: process.env.TELEGRAM_BOT_TOKEN || '',
  telegramChatIdEnv: process.env.TELEGRAM_CHAT_ID || '',
  mailEnabled: process.env.MAIL_ENABLED === 'true',
  // Gmail SMTP for password-reset codes. SMTP_PASS must be a Google
  // "App Password" for the SMTP_USER account, never the real Gmail password.
  // When either is unset the mailer no-ops (logs only) and the API still works.
  smtpUser: (process.env.SMTP_USER || '').trim(),
  smtpPass: process.env.SMTP_PASS || '',
  maxFailedLogins: 5,
  lockoutMinutes: 15,
};

if (!config.databaseUrl) console.warn('[config] DATABASE_URL is not set — set it in .env (see .env.example)');
if (!config.jwtSecret) {
  if (config.nodeEnv === 'production') throw new Error('JWT_SECRET must be set in production');
  console.warn('[config] JWT_SECRET is not set — using an insecure in-memory dev fallback');
  config.jwtSecret = 'dev-only-insecure-fallback-do-not-use-in-production';
}
module.exports = config;
