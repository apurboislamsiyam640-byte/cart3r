'use strict';

const { AccessToken, RoomServiceClient, TrackSource } = require('livekit-server-sdk');
const { fail } = require('../utils');

// LiveKit (live support screen-share, admin demo, group call, 1:1 calls).
//
// Credentials come ONLY from the LIVEKIT_URL / LIVEKIT_API_KEY /
// LIVEKIT_API_SECRET environment variables (set in Vercel). They are never
// stored in app_settings, returned by an API, or logged — and neither are
// the participant tokens minted here. When any variable is missing,
// isConfigured() is false and every operation fails cleanly with 503 so
// the rest of the backend keeps working before live is configured.
//
// The app connects to LIVEKIT_URL (wss://...); the RoomService HTTP API
// lives on the same host over https://.

const TOKEN_TTL = '6h';

// Friendly source names used by routes/live.js -> SDK TrackSource enum.
// canPublishSources in the video grant supersedes canPublish: a token
// with sources set may publish ONLY those track types.
const SOURCES = {
  camera: TrackSource.CAMERA,
  microphone: TrackSource.MICROPHONE,
  screen_share: TrackSource.SCREEN_SHARE,
  screen_share_audio: TrackSource.SCREEN_SHARE_AUDIO,
};

function env() {
  return {
    url: String(process.env.LIVEKIT_URL || '').trim(),
    apiKey: String(process.env.LIVEKIT_API_KEY || '').trim(),
    apiSecret: String(process.env.LIVEKIT_API_SECRET || '').trim(),
  };
}

function isConfigured() {
  const { url, apiKey, apiSecret } = env();
  return Boolean(url && apiKey && apiSecret);
}

/** Public wss:// URL the app connects to, or null when unconfigured. */
function livekitUrl() {
  return isConfigured() ? env().url : null;
}

function assertConfigured() {
  if (!isConfigured()) throw fail(503, 'Live service is not configured');
}

/**
 * Mint a participant token for one room.
 *   identity      stable participant identity (the user's UUID)
 *   name          display name shown to other participants
 *   role          'admin' | 'user' — carried in participant metadata JSON
 *   room          unguessable room name (support-<uuid>, demo-<uuid>, ...)
 *   canPublish    may publish tracks (restricted to `sources` when given)
 *   canSubscribe  may subscribe to other participants' tracks
 *   sources       e.g. ['microphone', 'screen_share'] (see SOURCES)
 * Data-channel publishing is always off: nothing in the app needs it.
 */
async function mintToken({ identity, name, role, room, canPublish, canSubscribe, sources }) {
  assertConfigured();
  const { apiKey, apiSecret } = env();
  const at = new AccessToken(apiKey, apiSecret, {
    identity: String(identity),
    name: name ? String(name).slice(0, 100) : undefined,
    ttl: TOKEN_TTL,
    metadata: JSON.stringify({ role: role === 'admin' ? 'admin' : 'user' }),
  });
  const grant = {
    roomJoin: true,
    room: String(room),
    canPublish: canPublish === true,
    canSubscribe: canSubscribe !== false,
    canPublishData: false,
  };
  if (Array.isArray(sources) && sources.length) {
    grant.canPublishSources = sources.map((s) => {
      const mapped = SOURCES[s];
      if (mapped === undefined) throw fail(500, `Unknown live track source: ${s}`);
      return mapped;
    });
    // Sources supersede canPublish server-side; keep both consistent.
    grant.canPublish = true;
  }
  at.addGrant(grant);
  return at.toJwt();
}

/** RoomServiceClient for server-side room control, or null if unconfigured. */
function roomService() {
  if (!isConfigured()) return null;
  const { url, apiKey, apiSecret } = env();
  const httpUrl = url.replace(/^wss:/i, 'https:').replace(/^ws:/i, 'http:');
  return new RoomServiceClient(httpUrl, apiKey, apiSecret);
}

function requireRoomService() {
  const client = roomService();
  if (!client) throw fail(503, 'Live service is not configured');
  return client;
}

/**
 * Grant/revoke a connected participant's publish permission (group-call
 * "speak" control). Permissions update atomically, so the full desired
 * set is sent: subscribe always on, data always off, and publishing —
 * when allowed — restricted to the microphone.
 */
async function updateParticipantPermission(room, identity, canPublish) {
  const client = requireRoomService();
  return client.updateParticipant(String(room), String(identity), {
    permission: {
      canPublish: canPublish === true,
      canSubscribe: true,
      canPublishData: false,
      canPublishSources: canPublish === true ? [TrackSource.MICROPHONE] : [],
    },
  });
}

/**
 * Mute a participant's published microphone track, if they have one.
 * Best-effort: returns true when a track was muted, false when the
 * participant/track was not found. Throws only when unconfigured or on
 * a LiveKit API error other than "not found" style failures are left to
 * the caller to tolerate.
 */
async function muteParticipantTrack(room, identity) {
  const client = requireRoomService();
  const participants = await client.listParticipants(String(room));
  const participant = participants.find((p) => p.identity === String(identity));
  if (!participant) return false;
  const mic = (participant.tracks || []).find(
    (t) => t.source === TrackSource.MICROPHONE
  );
  if (!mic || mic.muted) return false;
  await client.mutePublishedTrack(String(room), String(identity), mic.sid, true);
  return true;
}

async function listParticipants(room) {
  const client = requireRoomService();
  return client.listParticipants(String(room));
}

module.exports = {
  isConfigured,
  livekitUrl,
  mintToken,
  roomService,
  updateParticipantPermission,
  muteParticipantTrack,
  listParticipants,
  SOURCES,
};
