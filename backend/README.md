# CART3R Backend

Custom server for the CART3R Data Entry & Earning app.
**Node.js (Express) + PostgreSQL. No Firebase. No SMS collection or forwarding of any kind.**

Money is stored as integer paisa (৳1 = 100 paisa) and every balance change
happens server-side inside a database transaction with a ledger row in
`transactions` (unique `ref`). Clients can never set their own balance.

## Setup

```bash
cd backend
cp .env.example .env        # fill in your own DATABASE_URL and JWT_SECRET
npm install

# create the database and load the schema
createdb cart3r
psql "$DATABASE_URL" -f db/schema.sql
# (or: psql -d cart3r -f db/schema.sql)

# create the seed admin — password is read from ADMIN_PASSWORD in .env,
# never hardcoded; only its bcrypt hash is stored
npm run seed:admin

npm start                   # http://localhost:4000  (npm run dev for watch mode)
```

Seed admin e-mail (from the master plan): `apurboislamsiyam640@gmail.com`.
Set `ADMIN_WHATSAPP_NUMBER` in `.env` the first time you run the seed.

## Business rules implemented

- **Registration:** no OTP; duplicate Gmail **or** WhatsApp is rejected
  (unique constraints in `db/schema.sql`). Welcome bonus ৳50 is credited
  exactly once, in the same transaction as account + wallet creation.
  Accounts are never marked verified without verification.
- **Login:** Gmail *or* WhatsApp + password (bcrypt). 5 failed attempts →
  warning, temporary 15-minute lockout, audit log, and a Telegram admin
  alert. No permanent auto-ban.
- **Referrals:** unique code + link (`/register?ref=CODE`) per user; ৳20 to
  the owner on a valid registration. Self-referral is blocked (FK + check).
  If the new account shares an app instance id with an existing account the
  referral is held `pending` for admin review instead of being paid — the
  device id is an advisory signal only, never proof.
- **Tasks:** only the `data_entry` category is live; other categories return
  `{ coming_soon: true }`. Users start → submit; only an **admin approval**
  credits the reward (atomically, one time).
- **Withdrawals:** bKash / Nagad / Rocket; minimum from `app_settings`
  (default ৳200, admin-changeable). Amount is held (available → pending) at
  request time. Status flow `pending → processing → approved → paid`
  (or `rejected`, which refunds the hold). Paying uses a conditional UPDATE
  that claims the row, plus a unique `transaction_ref` and a DB check tying
  `paid` to `paid_at` — a withdrawal cannot be paid twice.
- **Admin:** every `/api/admin/*` route re-checks the role **on the server**
  (`users.role='admin'` + a row in `admin_users`). The app merely hiding the
  panel is not treated as security. Optional admin PIN (bcrypt-hashed) is a
  second in-app lock.
- **Telegram alerts:** app events only — new registration, withdraw request,
  task submission, suspicious login, flagged referral. Bot token + chat id
  live only on the server (`app_settings` via the admin settings endpoint,
  or env vars). The token is never sent to the mobile app; the settings GET
  returns only `telegram_bot_token_set: true/false`.
- **Notifications:** in-app list + admin broadcast. **Push/FCM is out of
  scope for v1** by design (see master plan) — in-app notifications and
  Telegram admin alerts cover v1.
- **Password reset:** token flow exists (hashed token, 1-hour expiry), but
  e-mail delivery is a **stub** — no mail provider is configured and no mail
  credentials are invented. In development the token is printed to the
  server console only. Set `MAIL_ENABLED=true` and wire a real provider to
  go live.

## API list

Base: `/api`. All non-auth routes need `Authorization: Bearer <JWT>`.

### Auth — `/api/auth`
| Method | Path | Notes |
|---|---|---|
| POST | `/register` | `{full_name, gmail, whatsapp_number, password, referral_code?, app_instance_id?}` → 201 `{token, user}` |
| POST | `/login` | `{identifier, password}` — identifier is Gmail **or** WhatsApp |
| GET / PUT | `/me` | current user / update profile |
| POST | `/change-password` | `{current_password, new_password}` |
| POST | `/forgot-password` / `/reset-password` | stub e-mail delivery, see above |
| POST | `/logout` | client discards token (stateless JWT) |

### Wallet — `/api/wallet`
| GET | `/` | balances (available / pending / total / bonuses / earnings / withdrawn) |
| GET | `/transactions` | paginated ledger (`?limit&offset`) |

### Tasks — `/api/tasks`
| GET | `/` | published Data Entry tasks; `?category=survey` → `{coming_soon:true}` |
| GET | `/:id` · `/mine` | detail · my submissions |
| POST | `/:id/start` · `/:id/submit` | start / submit `{submission_note?, proof_url?}` |

### Referrals — `/api/referrals`
| GET | `/me` | my code, link, stats, history (pending/approved/rejected) |

### Withdrawals — `/api/withdrawals`
| POST | `/` | `{method, account_number, amount}` (amount in taka) |
| GET | `/mine` | my withdrawals |

### Notifications — `/api/notifications`
| GET | `/` · POST | `/:id/read` | in-app notifications (own + broadcasts) |

### Admin — `/api/admin` (server-side admin role required)
| Area | Endpoints |
|---|---|
| Users | `GET /users?q=`, `GET /users/:id`, `POST /users/:id/ban\|suspend\|restore` |
| Tasks | `GET/POST /tasks`, `PUT/DELETE /tasks/:id`, `POST /tasks/:id/publish\|unpublish` |
| Submissions | `GET /submissions?status=`, `POST /submissions/:id/approve\|reject` |
| Referrals | `GET /referrals/pending`, `POST /referrals/:id/approve\|reject` |
| Withdrawals | `GET /withdrawals?status=`, `POST /withdrawals/:id/process\|approve\|reject\|pay` |
| Reports | `GET /reports` — users, bonuses, task and withdrawal totals |
| Settings | `GET /settings` (token masked), `PUT /settings` — money settings in taka; `telegram_bot_token`, `telegram_chat_id` server-side only |
| PIN | `POST /pin/set`, `POST /pin/verify` |
| Other | `POST /notifications/broadcast`, `GET /audit-logs` |

## Layout

```
db/schema.sql            tables, constraints, default settings
src/index.js             app, rate limiting, error handler
src/config.js  src/db.js env config · pg pool + withTx + settings helpers
src/middleware/auth.js   JWT auth + server-side admin guard
src/services/telegram.js server-only Telegram admin alerts
src/services/notifications.js  in-app notifications
src/routes/*.js          auth, wallet, tasks, referrals, withdrawals,
                         notifications, admin
src/seed_admin.js        npm run seed:admin
```

## Known gaps / v2

- No automated test suite yet; routes were syntax-checked with `node --check`.
- No live PostgreSQL was available in the build environment, so the schema
  and queries have not been run against a real database yet — run the setup
  steps above for the first integration check.
- Password-reset e-mail delivery stub (above); JWT logout is client-side
  (no denylist); proof-image upload is by URL (no file storage yet);
  push notifications (FCM) intentionally deferred for v1.
