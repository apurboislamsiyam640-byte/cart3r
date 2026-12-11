'use strict';

const crypto = require('crypto');
const { pool } = require('../db');

// Firebase Cloud Messaging (FCM HTTP v1) sender.
//
// The service-account JSON is provided only through the
// FIREBASE_SERVICE_ACCOUNT environment variable. It is never stored in
// app_settings, returned by an API, or logged. When the variable is unset
// or invalid, every send is a graceful no-op so the rest of the backend
// keeps working before push is configured.
//
// No Firebase/Admin SDK dependency is used: this file creates the
// short-lived RS256 OAuth2 JWT with Node crypto, exchanges it for an
// access token, caches that token until shortly before expiry, and sends
// one FCM HTTP v1 request per registered device token.

const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const DEFAULT_TOKEN_URL = 'https://oauth2.googleapis.com/token';
const SEND_CONCURRENCY = 20;

let cachedRawServiceAccount;
let cachedServiceAccount;
let cachedAccessToken = null;
let cachedAccessTokenExpiresAt = 0;
let accessTokenPromise = null;

function base64UrlJson(value) {
  return Buffer.from(JSON.stringify(value)).toString('base64url');
}

function serviceAccount() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (raw === cachedRawServiceAccount) return cachedServiceAccount;
  cachedRawServiceAccount = raw;
  cachedServiceAccount = null;
  cachedAccessToken = null;
  cachedAccessTokenExpiresAt = 0;
  accessTokenPromise = null;

  if (!raw || !String(raw).trim()) return null;
  try {
    const parsed = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object' ||
        !parsed.project_id || !parsed.client_email || !parsed.private_key) {
      console.error('[push] FIREBASE_SERVICE_ACCOUNT is missing required fields; push disabled');
      return null;
    }
    cachedServiceAccount = {
      projectId: String(parsed.project_id),
      clientEmail: String(parsed.client_email),
      // Environment-variable UIs sometimes preserve escaped newlines in the
      // PEM. Normalize them without ever printing the key.
      privateKey: String(parsed.private_key).replace(/\\n/g, '\n'),
      tokenUrl: String(parsed.token_uri || DEFAULT_TOKEN_URL),
    };
    return cachedServiceAccount;
  } catch (_) {
    console.error('[push] FIREBASE_SERVICE_ACCOUNT is not valid JSON; push disabled');
    return null;
  }
}

async function fetchAccessToken(account) {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = [
    base64UrlJson({ alg: 'RS256', typ: 'JWT' }),
    base64UrlJson({
      iss: account.clientEmail,
      scope: FCM_SCOPE,
      aud: account.tokenUrl,
      iat: now,
      exp: now + 3600,
    }),
  ].join('.');

  const signer = crypto.createSign('RSA-SHA256');
  signer.update(unsigned);
  signer.end();
  const assertion = `${unsigned}.${signer.sign(account.privateKey).toString('base64url')}`;

  const response = await fetch(account.tokenUrl, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion,
    }),
    signal: AbortSignal.timeout(15000),
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok || !payload.access_token) {
    throw new Error(`OAuth token exchange failed (HTTP ${response.status})`);
  }
  const expiresIn = Number(payload.expires_in || 3600);
  cachedAccessToken = String(payload.access_token);
  cachedAccessTokenExpiresAt = Date.now() +
    Math.max(60, (Number.isFinite(expiresIn) ? expiresIn : 3600) - 60) * 1000;
  return cachedAccessToken;
}

async function accessToken(account) {
  if (cachedAccessToken && Date.now() < cachedAccessTokenExpiresAt) {
    return cachedAccessToken;
  }
  if (!accessTokenPromise) {
    accessTokenPromise = fetchAccessToken(account)
      .finally(() => { accessTokenPromise = null; });
  }
  return accessTokenPromise;
}

function cleanData(data) {
  const out = {};
  if (!data || typeof data !== 'object') return out;
  for (const [key, value] of Object.entries(data)) {
    if (value === undefined || value === null) continue;
    // FCM data payload values must all be strings.
    out[String(key)] = String(value);
  }
  return out;
}

function isInvalidTokenResponse(status, payload) {
  const error = payload && payload.error ? payload.error : {};
  const details = Array.isArray(error.details) ? error.details : [];
  const codes = details
    .map((detail) => detail && detail.errorCode)
    .filter(Boolean)
    .map(String);
  if (codes.includes('UNREGISTERED') ||
      codes.includes('INVALID_REGISTRATION_TOKEN')) {
    return true;
  }
  // FCM uses NOT_FOUND for a token that is no longer registered. Do not
  // delete on a generic INVALID_ARGUMENT: that can describe a malformed
  // message rather than a dead device token.
  return status === 404 && String(error.status || '') === 'NOT_FOUND';
}

async function deleteToken(token) {
  try {
    await pool.query('DELETE FROM device_tokens WHERE token=$1', [token]);
  } catch (_) {
    // Cleanup is best-effort; a later send can retry it.
  }
}

async function sendToToken(account, token, message) {
  const url = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.projectId)}/messages:send`;
  const body = {
    message: {
      token,
      notification: {
        title: String(message.title || 'Data entry Homework'),
        body: String(message.body || ''),
      },
      data: cleanData(message.data),
      android: {
        priority: 'high',
        notification: {
          channel_id: 'cart3r_default',
          click_action: 'FLUTTER_NOTIFICATION_CLICK',
        },
      },
    },
  };

  let response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${await accessToken(account)}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(15000),
  });

  // A cached token can be revoked/expire early. Refresh once on 401.
  if (response.status === 401) {
    cachedAccessToken = null;
    cachedAccessTokenExpiresAt = 0;
    response = await fetch(url, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${await accessToken(account)}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(15000),
    });
  }

  const payload = await response.json().catch(() => ({}));
  if (response.ok) return true;
  if (isInvalidTokenResponse(response.status, payload)) {
    await deleteToken(token);
  } else {
    const code = payload && payload.error
      ? String(payload.error.status || response.status)
      : String(response.status);
    console.error(`[push] FCM send failed (HTTP ${response.status}, ${code})`);
  }
  return false;
}

// Error description including the underlying cause (e.g. undici
// "fetch failed" hides ECONNRESET/DNS/TLS detail in err.cause).
// Never includes tokens or secrets.
function describeError(err) {
  if (!err) return 'unknown error';
  let text = err.message ? String(err.message) : String(err);
  const cause = err.cause;
  if (cause) {
    const code = cause.code ? String(cause.code) : '';
    const msg = cause.message ? String(cause.message) : String(cause);
    text += ` (cause: ${code ? code + ' ' : ''}${msg})`;
  }
  return text;
}

async function sendToTokens(tokens, message) {
  const account = serviceAccount();
  if (!account) {
    console.log('[push] FIREBASE_SERVICE_ACCOUNT unset; push skipped');
    return;
  }
  const uniqueTokens = [...new Set((tokens || []).filter(Boolean).map(String))];
  if (!uniqueTokens.length) return;

  // Validate/obtain OAuth before fan-out so a bad key produces one log
  // line instead of one failure per device.
  await accessToken(account);

  for (let i = 0; i < uniqueTokens.length; i += SEND_CONCURRENCY) {
    const batch = uniqueTokens.slice(i, i + SEND_CONCURRENCY);
    await Promise.all(batch.map(async (token) => {
      try {
        await sendToToken(account, token, message);
      } catch (err) {
        console.error(`[push] FCM send error: ${describeError(err)}`);
      }
    }));
  }
}

async function sendPushToUsers(userIds, message) {
  try {
    const ids = [...new Set((userIds || []).filter(Boolean).map(String))];
    if (!ids.length) return;
    if (!serviceAccount()) {
      console.log('[push] FIREBASE_SERVICE_ACCOUNT unset; push skipped');
      return;
    }
    const { rows } = await pool.query(
      'SELECT token FROM device_tokens WHERE user_id = ANY($1::uuid[])',
      [ids]
    );
    await sendToTokens(rows.map((row) => row.token), message || {});
  } catch (err) {
    console.error(`[push] sendPushToUsers failed: ${describeError(err)}`);
  }
}

async function sendPushToAll(message) {
  try {
    const msg = message || {};
    if (!serviceAccount()) {
      console.log('[push] FIREBASE_SERVICE_ACCOUNT unset; push skipped');
      return;
    }
    const excludeUserId = msg.excludeUserId ? String(msg.excludeUserId) : null;
    const { rows } = excludeUserId
      ? await pool.query(
          'SELECT token FROM device_tokens WHERE user_id <> $1',
          [excludeUserId]
        )
      : await pool.query('SELECT token FROM device_tokens');
    await sendToTokens(rows.map((row) => row.token), msg);
  } catch (err) {
    console.error(`[push] sendPushToAll failed: ${describeError(err)}`);
  }
}

module.exports = { sendPushToUsers, sendPushToAll };
