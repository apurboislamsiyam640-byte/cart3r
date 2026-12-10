'use strict';
const { fail } = require('./utils');

// Shared base64-JPEG validation for images stored as text in the DB
// (profile photos, banners, task images, feed posts, link cards — the
// backend runs on serverless, which has no durable filesystem).
// Same rules everywhere: optional data-URI prefix stripped, strict
// base64, decoded-size cap, JPEG magic bytes.

const IMAGE_MAX_BYTES = 800 * 1024;

/**
 * Reads imageData / image_data from a request body and validates it.
 * Returns the cleaned base64 string, or null when the image is absent
 * and not required. Throws a 400 (fail) on invalid input.
 */
function cleanJpegImage(body, { required = false, label = 'Image' } = {}) {
  const raw = (body || {}).imageData !== undefined
    ? (body || {}).imageData
    : (body || {}).image_data;
  if (raw === undefined || raw === null || String(raw).trim() === '') {
    if (required) throw fail(400, `${label} is required`);
    return null;
  }
  let s = String(raw).trim();
  const dataUri = s.match(/^data:image\/[a-zA-Z0-9.+-]+;base64,(.*)$/s);
  if (dataUri) s = dataUri[1];
  s = s.replace(/\s+/g, '');
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(s) || s.length % 4 !== 0) {
    throw fail(400, `Invalid ${label.toLowerCase()} data`);
  }
  const buf = Buffer.from(s, 'base64');
  if (buf.length === 0 || buf.length > IMAGE_MAX_BYTES) {
    throw fail(400, `${label} is too large (max 800 KB)`);
  }
  if (!(buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF)) {
    throw fail(400, `${label} must be a JPEG image`);
  }
  return s;
}

module.exports = { cleanJpegImage, IMAGE_MAX_BYTES };
