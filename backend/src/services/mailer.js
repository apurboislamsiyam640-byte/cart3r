'use strict';
/**
 * Outbound e-mail via Gmail SMTP (nodemailer).
 *
 * Credentials come from the environment only:
 *   SMTP_USER — the Gmail address mail is sent from
 *   SMTP_PASS — a Google "App Password" for that account (NOT the real
 *               Gmail password; the owner generates it in Google Account
 *               settings after enabling 2-Step Verification)
 *
 * If either variable is missing the mailer is DISABLED: sends are logged
 * and skipped, and this module never throws — the API (e.g. the
 * forgot-password endpoint) keeps working before the owner configures it.
 */
const nodemailer = require('nodemailer');
const config = require('../config');

const configured = Boolean(config.smtpUser && config.smtpPass);

let transporter = null;
if (configured) {
  transporter = nodemailer.createTransport({
    host: 'smtp.gmail.com',
    port: 465,
    secure: true,
    auth: { user: config.smtpUser, pass: config.smtpPass },
  });
} else {
  console.warn('[mail] SMTP_USER/SMTP_PASS are not set — e-mail is disabled (sends will be logged only)');
}

/** Send one message. Returns true when actually sent; never throws. */
async function sendMail({ to, subject, text, html }) {
  if (!transporter) {
    console.log(`[mail:disabled] would send to ${to} — subject: ${subject}`);
    return false;
  }
  try {
    await transporter.sendMail({
      from: `"Data entry Homework" <${config.smtpUser}>`,
      to,
      subject,
      text,
      html,
    });
    return true;
  } catch (err) {
    // A mail failure must never break the API request that triggered it.
    console.error(`[mail] failed to send to ${to}:`, err.message);
    return false;
  }
}

/** Password-reset code e-mail (Bengali first, then English). */
async function sendPasswordResetCode(to, code) {
  const subject = 'CART3R — পাসওয়ার্ড রিসেট কোড / Password Reset Code';
  const text = [
    'CART3R — পাসওয়ার্ড রিসেট',
    '',
    `আপনার পাসওয়ার্ড রিসেট কোড: ${code}`,
    '',
    'কোডটি ১০ মিনিটের মধ্যে ব্যবহার করুন। কোডটি কারো সঙ্গে শেয়ার করবেন না।',
    'আপনি যদি পাসওয়ার্ড রিসেটের অনুরোধ না করে থাকেন, তাহলে এই ইমেইলটি উপেক্ষা করুন — আপনার পাসওয়ার্ড বদলাবে না।',
    '',
    '— CART3R টিম',
    '',
    '----------------------------------------',
    '',
    'CART3R — Password Reset',
    '',
    `Your password reset code is: ${code}`,
    '',
    'This code expires in 10 minutes. Never share it with anyone.',
    'If you did not request a password reset, ignore this e-mail — your password will not change.',
    '',
    '— Team CART3R',
  ].join('\n');
  const html = `
    <div style="font-family:Arial,Helvetica,sans-serif;max-width:480px;margin:0 auto;color:#1a1a2e">
      <h2 style="color:#6C2BD9;margin-bottom:4px">CART3R</h2>
      <p style="margin-top:0;color:#555">পাসওয়ার্ড রিসেট / Password Reset</p>
      <p>আপনার পাসওয়ার্ড রিসেট কোড:</p>
      <p style="font-size:32px;font-weight:bold;letter-spacing:8px;text-align:center;
                background:#f2eefc;border-radius:8px;padding:16px 0;margin:16px 0">${code}</p>
      <p>কোডটি <b>১০ মিনিটের</b> মধ্যে ব্যবহার করুন। কোডটি কারো সঙ্গে শেয়ার করবেন না।</p>
      <p>আপনি যদি এই অনুরোধ না করে থাকেন, ইমেইলটি উপেক্ষা করুন — আপনার পাসওয়ার্ড বদলাবে না।</p>
      <hr style="border:none;border-top:1px solid #ddd;margin:20px 0">
      <p>Your password reset code is shown above. It expires in <b>10 minutes</b>. Never share it with anyone.</p>
      <p>If you did not request a password reset, ignore this e-mail — your password will not change.</p>
      <p style="color:#888;font-size:12px">— Team CART3R</p>
    </div>`;
  return sendMail({ to, subject, text, html });
}

module.exports = { sendMail, sendPasswordResetCode, mailConfigured: configured };
