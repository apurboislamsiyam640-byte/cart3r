'use strict';
/**
 * Vercel serverless entry point.
 * vercel.json rewrites every path to this file; the Express app exported
 * from src/index.js is itself a valid (req, res) handler, so Vercel can
 * invoke it directly. Locally / on Render, src/index.js is started with
 * `node src/index.js` as before — this file is only used by Vercel.
 */
const app = require('../src/index');

module.exports = app;
