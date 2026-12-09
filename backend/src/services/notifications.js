'use strict';
/** In-app notifications (v1). Push/FCM is intentionally out of scope — see README. */
async function createNotification(db, { userId = null, type = 'announcement', title, body = '', data = {} }) {
  await db.query(
    'INSERT INTO notifications(user_id, type, title, body, data) VALUES ($1,$2,$3,$4,$5)',
    [userId, type, title, body, JSON.stringify(data)]
  );
}
module.exports = { createNotification };
