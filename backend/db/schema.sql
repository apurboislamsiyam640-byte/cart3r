-- CART3R schema — PostgreSQL 13+
-- Money is stored as integer paisa (1 BDT = 100 paisa) to avoid float errors.
-- All balance changes happen server-side inside DB transactions.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------- users
CREATE TABLE IF NOT EXISTS users (
  id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name             TEXT NOT NULL,
  gmail                 TEXT NOT NULL UNIQUE,           -- stored lower-cased by the API
  whatsapp_number       TEXT NOT NULL UNIQUE,
  password_hash         TEXT NOT NULL,
  role                  TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user','admin')),
  status                TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','banned')),
  is_verified           BOOLEAN NOT NULL DEFAULT FALSE, -- no OTP in v1, so never auto-verified
  referral_code         TEXT NOT NULL UNIQUE,
  referred_by_user_id   UUID REFERENCES users(id) ON DELETE SET NULL,
  app_instance_id       TEXT,                           -- advisory fraud signal only, NOT proof
  failed_login_count    INTEGER NOT NULL DEFAULT 0,
  locked_until          TIMESTAMPTZ,
  last_login_at         TIMESTAMPTZ,
  password_reset_token_hash TEXT,
  password_reset_expires TIMESTAMPTZ,
  created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (referred_by_user_id IS NULL OR referred_by_user_id <> id)  -- no self-referral at DB level
);

CREATE TABLE IF NOT EXISTS user_profiles (
  user_id       UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  avatar_url    TEXT,
  address       TEXT,
  language      TEXT NOT NULL DEFAULT 'bn' CHECK (language IN ('bn','en')),
  level         INTEGER NOT NULL DEFAULT 1,
  last_daily_reward_date DATE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------- wallets
CREATE TABLE IF NOT EXISTS wallets (
  user_id             UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  available_paisa     BIGINT NOT NULL DEFAULT 0 CHECK (available_paisa >= 0),
  pending_paisa       BIGINT NOT NULL DEFAULT 0 CHECK (pending_paisa >= 0),
  welcome_bonus_paisa BIGINT NOT NULL DEFAULT 0,
  task_earnings_paisa BIGINT NOT NULL DEFAULT 0,
  referral_earnings_paisa BIGINT NOT NULL DEFAULT 0,
  total_withdrawn_paisa   BIGINT NOT NULL DEFAULT 0,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- ------------------------------------------------------------ transactions
CREATE TABLE IF NOT EXISTS transactions (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  type            TEXT NOT NULL CHECK (type IN (
                    'welcome_bonus','referral_bonus','task_reward','daily_reward','daily_bonus',
                    'withdraw_hold','withdraw_refund','withdraw_paid','admin_adjustment')),
  amount_paisa    BIGINT NOT NULL,             -- signed: credit +, debit -
  balance_after_paisa BIGINT NOT NULL,
  ref             TEXT NOT NULL UNIQUE,        -- unique transaction reference, e.g. TX-<uuid>
  related_type    TEXT,
  related_id      UUID,
  note            TEXT,
  metadata        JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_transactions_user_created ON transactions(user_id, created_at DESC);

-- Migration for databases created before 'daily_bonus' was allowed: the
-- CREATE TABLE above is IF NOT EXISTS, so an existing transactions table
-- still carries the old CHECK. Drop any type CHECK that lacks 'daily_bonus'
-- and re-add the widened one. Idempotent — safe on every setup run.
DO $$
DECLARE c record;
BEGIN
  FOR c IN
    SELECT conname FROM pg_constraint
     WHERE conrelid = 'transactions'::regclass AND contype = 'c'
       AND pg_get_constraintdef(oid) LIKE '%daily_reward%'
       AND pg_get_constraintdef(oid) NOT LIKE '%daily_bonus%'
  LOOP
    EXECUTE format('ALTER TABLE transactions DROP CONSTRAINT %I', c.conname);
  END LOOP;
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
     WHERE conrelid = 'transactions'::regclass AND conname = 'transactions_type_check'
  ) THEN
    ALTER TABLE transactions ADD CONSTRAINT transactions_type_check CHECK (type IN (
      'welcome_bonus','referral_bonus','task_reward','daily_reward','daily_bonus',
      'withdraw_hold','withdraw_refund','withdraw_paid','admin_adjustment'));
  END IF;
END $$;

-- ------------------------------------------------------------------ tasks
CREATE TABLE IF NOT EXISTS tasks (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title           TEXT NOT NULL,
  description     TEXT NOT NULL DEFAULT '',
  category        TEXT NOT NULL DEFAULT 'data_entry' CHECK (category IN (
                    'data_entry','survey','video','app_install','image_tagging','other',
                    'facebook','youtube','instagram','whatsapp','gmail')),
  google_sheets_url TEXT,
  google_forms_url  TEXT,
  instructions    TEXT NOT NULL DEFAULT '',
  submission_instructions TEXT NOT NULL DEFAULT '',
  reward_paisa    BIGINT NOT NULL DEFAULT 1000 CHECK (reward_paisa >= 0),
  estimated_minutes INTEGER,
  deadline        TIMESTAMPTZ,
  status          TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','unpublished')),
  created_by      UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS task_submissions (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id         UUID NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status          TEXT NOT NULL DEFAULT 'running' CHECK (status IN ('running','submitted','approved','rejected')),
  submission_note TEXT,
  proof_url       TEXT,
  started_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  submitted_at    TIMESTAMPTZ,
  reviewed_by     UUID REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at     TIMESTAMPTZ,
  review_note     TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (task_id, user_id)  -- one working submission per user per task; a rejection re-opens the same row
);
CREATE INDEX IF NOT EXISTS idx_submissions_status ON task_submissions(status, created_at DESC);

-- -------------------------------------------------------------- referrals
CREATE TABLE IF NOT EXISTS referrals (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  referrer_user_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  referred_user_id  UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  referral_code     TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  reward_paisa      BIGINT NOT NULL DEFAULT 0,
  device_match_flag BOOLEAN NOT NULL DEFAULT FALSE, -- same app_instance_id seen: advisory, needs admin review
  reviewed_by       UUID REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at       TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (referrer_user_id <> referred_user_id)
);

-- ------------------------------------------------------------ withdrawals
CREATE TABLE IF NOT EXISTS withdrawals (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  method          TEXT NOT NULL CHECK (method IN ('bkash','nagad','rocket')),
  account_number  TEXT NOT NULL,
  amount_paisa    BIGINT NOT NULL CHECK (amount_paisa > 0),
  status          TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','processing','approved','rejected','paid')),
  transaction_ref TEXT NOT NULL UNIQUE,
  reviewed_by     UUID REFERENCES users(id) ON DELETE SET NULL,
  paid_by         UUID REFERENCES users(id) ON DELETE SET NULL,
  paid_at         TIMESTAMPTZ,
  admin_note      TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  -- a withdrawal can only be 'paid' with a paid_at stamp, and the pay
  -- endpoint additionally claims the row with a conditional UPDATE so it
  -- can never be paid twice.
  CHECK ((status = 'paid') = (paid_at IS NOT NULL))
);
CREATE INDEX IF NOT EXISTS idx_withdrawals_status ON withdrawals(status, created_at DESC);

-- ------------------------------------------------------------ notifications
CREATE TABLE IF NOT EXISTS notifications (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID REFERENCES users(id) ON DELETE CASCADE, -- NULL = broadcast to everyone
  type        TEXT NOT NULL DEFAULT 'announcement',
  title       TEXT NOT NULL,
  body        TEXT NOT NULL DEFAULT '',
  data        JSONB NOT NULL DEFAULT '{}'::jsonb,
  read_at     TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at DESC);

-- --------------------------------------------------------------- support
-- In-app support chat: one flat message stream per user (the admin side
-- groups by user_id for its conversation list). read_by_admin_at drives
-- the admin's unread badges; read_by_user_at the user's. WhatsApp stays
-- as a second contact channel — this table is the in-app one.
CREATE TABLE IF NOT EXISTS support_messages (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id          UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  sender           TEXT NOT NULL CHECK (sender IN ('user','admin')),
  message          TEXT NOT NULL,
  read_by_admin_at TIMESTAMPTZ,
  read_by_user_at  TIMESTAMPTZ,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_support_messages_user_created ON support_messages(user_id, created_at);
-- Support chat photos/screenshots (base64 JPEG, validated in routes/support.js).
-- message stays NOT NULL; an image-only message stores '' as its text.
ALTER TABLE support_messages ADD COLUMN IF NOT EXISTS image_data TEXT;

-- ------------------------------------------------------------------ admin
CREATE TABLE IF NOT EXISTS admin_users (
  user_id     UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  permissions JSONB NOT NULL DEFAULT '{"all":true}'::jsonb,
  pin_hash    TEXT,  -- optional second lock for the in-app Admin Panel, bcrypt-hashed, set by the admin
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS audit_logs (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  action      TEXT NOT NULL,
  entity_type TEXT,
  entity_id   TEXT,
  ip          TEXT,
  metadata    JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_audit_created ON audit_logs(created_at DESC);

-- --------------------------------------------------------------- settings
CREATE TABLE IF NOT EXISTS app_settings (
  key         TEXT PRIMARY KEY,
  value       JSONB NOT NULL,
  updated_by  UUID REFERENCES users(id) ON DELETE SET NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

INSERT INTO app_settings (key, value) VALUES
  ('welcome_bonus_paisa', '5000'::jsonb),          -- ৳50
  ('referral_bonus_paisa', '2000'::jsonb),         -- ৳20
  ('default_task_reward_paisa', '1000'::jsonb),    -- ৳10
  ('min_withdraw_paisa', '20000'::jsonb),          -- ৳200 (admin-changeable)
  ('min_referrals_for_withdraw', '3'::jsonb),      -- withdraw requires 3 approved referrals
  ('daily_bonus_paisa', '0'::jsonb),               -- ৳0 = daily bonus off until admin sets an amount
  ('active_task_category', '"data_entry"'::jsonb), -- only Data Entry is live in v1
  ('home_banner_text', '""'::jsonb),               -- admin-editable home banner text ("" = hidden)
  ('app_notice_text', '""'::jsonb),                -- admin-editable notice text ("" = hidden)
  ('support_whatsapp', '""'::jsonb), -- unused: personal number not shown
  ('support_telegram', '""'::jsonb),               -- admin-editable support Telegram handle/link
  ('coming_soon_text', '"শীঘ্রই আসছে"'::jsonb),     -- admin-editable Coming Soon label
  ('telegram_bot_token', '""'::jsonb),             -- server-side only, set via Admin Panel / env
  ('telegram_chat_id', '""'::jsonb),               -- server-side only
  ('telegram_gate_enabled', 'false'::jsonb),       -- channel-join gate: ships OFF; the owner activates it from the Admin Panel only after the bot token is configured (otherwise users would be locked out)
  ('telegram_channel_username', '"dataentrywork640"'::jsonb), -- public channel users must join (no @)
  ('telegram_channel_url', '"https://t.me/dataentrywork640"'::jsonb), -- channel invite link shown by the bot
  ('telegram_bot_username', '"Otphaker_bot"'::jsonb), -- bot users /start (deep link) to link their Telegram account
  ('telegram_webhook_secret', '""'::jsonb),        -- auto-generated server-side on first use; never exposed via any API
  ('latest_version_code', '2'::jsonb),             -- newest APK version code (in-app update check)
  ('latest_version_name', '"1.1.0"'::jsonb),       -- newest APK version name shown in the update popup
  ('update_url', '"https://github.com/apurboislamsiyam640-byte/cart3r/releases/latest/download/CART3R.apk"'::jsonb), -- APK download link (GitHub latest release)
  ('update_message', '"নতুন আপডেট এসেছে! আরও ভালো অভিজ্ঞতার জন্য এখনই আপডেট করুন।"'::jsonb), -- update popup message
  ('task_limit_count', '30'::jsonb),              -- max tasks a user may submit per rolling window (0 = limit off)
  ('task_limit_window_hours', '2'::jsonb),        -- rolling window length (hours) for the task limit
  ('force_update', 'false'::jsonb),               -- true = update popup cannot be dismissed
  ('home_layout', '[{"id":"header","visible":true},{"id":"notice","visible":true},{"id":"banner","visible":true},{"id":"balance","visible":true},{"id":"welcome_bonus","visible":true},{"id":"quick_actions","visible":true},{"id":"link_cards","visible":true},{"id":"more_tasks","visible":true},{"id":"progress","visible":true},{"id":"invite","visible":true}]'::jsonb), -- Home section order + visibility, admin-editable (see src/home-layout.js)
  ('ads_enabled', 'false'::jsonb),                 -- Adsterra ads master switch (Admin Panel); off until the owner pastes his codes
  ('ad_banner_home_code', '""'::jsonb),            -- pasted banner/native code shown at the bottom of Home ("" = no ad)
  ('ad_banner_tasks_code', '""'::jsonb),           -- pasted banner code shown on the Tasks screen
  ('ad_banner_wallet_code', '""'::jsonb),          -- pasted banner code shown at the bottom of Wallet
  ('ad_banner_profile_code', '""'::jsonb),         -- pasted banner code shown at the bottom of Profile
  ('ad_direct_1_title', '""'::jsonb),              -- Direct Link #1: label of the sponsored card on Home
  ('ad_direct_1_url', '""'::jsonb),                -- Direct Link #1: URL opened (externally) when a user taps the card
  ('ad_direct_2_title', '""'::jsonb),              -- Direct Link #2 label
  ('ad_direct_2_url', '""'::jsonb),                -- Direct Link #2 URL
  ('ad_direct_3_title', '""'::jsonb),              -- Direct Link #3 label
  ('ad_direct_3_url', '""'::jsonb),                -- Direct Link #3 URL
  ('ad_break_enabled', 'false'::jsonb),            -- sponsored break (visible full-screen ad page at natural break points)
  ('ad_break_url', '""'::jsonb),                   -- sponsored break page URL (usually a Direct Link)
  ('ad_break_max_per_day', '1'::jsonb),            -- max sponsored breaks per user per day (0-10)
  ('app_theme', '"midnight_neon"'::jsonb),        -- active app design; one of the 7 built-in themes, admin-editable (see routes/admin.js)
  ('app_icon', '"default"'::jsonb),                 -- active launcher icon; one of the 22 built-in icons, admin-editable (see routes/admin.js)
  ('feed_enabled', 'true'::jsonb),                  -- community Feed tab on/off (Admin Panel); off hides the tab and blocks feed APIs
  ('feed_max_posts_per_day', '5'::jsonb),           -- max feed posts per user per Asia/Dhaka day (0 = unlimited)
  ('feed_push_enabled', 'true'::jsonb),             -- push every new feed post to other users (Admin Panel on/off)
  ('app_language', '"en"'::jsonb)                   -- default app language 'en'|'bn' (Admin Panel); a user's own Settings choice always wins
ON CONFLICT (key) DO NOTHING;

-- ------------------------------------------- user_no + profile photo
-- user_no is the permanent, human-friendly sequential User ID shown in the
-- app ("User ID: #<user_no>"). It is assigned automatically by the sequence
-- default, existing rows are backfilled in registration order, and NO API
-- endpoint can change it. This whole block is idempotent: setup-db.js
-- re-runs this file on every deploy.
CREATE SEQUENCE IF NOT EXISTS users_user_no_seq AS BIGINT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS user_no BIGINT;
ALTER TABLE users ALTER COLUMN user_no SET DEFAULT nextval('users_user_no_seq');
DO $$
DECLARE max_no BIGINT;
BEGIN
  UPDATE users u
     SET user_no = s.n
    FROM (
      SELECT id, (SELECT COALESCE(MAX(user_no), 0) FROM users)
                 + row_number() OVER (ORDER BY created_at, id) AS n
        FROM users WHERE user_no IS NULL
    ) s
   WHERE u.id = s.id;
  SELECT MAX(user_no) INTO max_no FROM users;
  IF max_no IS NOT NULL THEN
    PERFORM setval('users_user_no_seq', max_no);
  END IF;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_user_no ON users(user_no);
ALTER TABLE users ALTER COLUMN user_no SET NOT NULL;

-- Profile photos are stored as base64 JPEG text in the DB: the backend runs
-- on serverless (Vercel), which has no durable local filesystem, so avatars
-- cannot live as uploaded files.
ALTER TABLE user_profiles ADD COLUMN IF NOT EXISTS avatar_data TEXT;

-- ------------------------------------------------- Telegram join gate
-- telegram_user_id: the Telegram account the user linked by /start-ing the
-- bot with their personal deep-link code (telegram_link_code, single-use).
-- telegram_joined_at: set only after the server verifies channel membership
-- via the Bot API (getChatMember) — the app never decides this itself.
-- One Telegram account can be linked to only one app account (and one link
-- code is valid for one account), enforced by the partial unique indexes.
ALTER TABLE users ADD COLUMN IF NOT EXISTS telegram_user_id BIGINT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS telegram_joined_at TIMESTAMPTZ;
ALTER TABLE users ADD COLUMN IF NOT EXISTS telegram_link_code TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_telegram_user_id
  ON users(telegram_user_id) WHERE telegram_user_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_telegram_link_code
  ON users(telegram_link_code) WHERE telegram_link_code IS NOT NULL;

-- ------------------------------------------------- home banner carousel
-- Admin-created sliding banners shown on the Home dashboard. Like profile
-- photos, images are base64 JPEG text in the DB (serverless has no durable
-- filesystem). expires_at NULL = the banner stays until the admin deletes
-- or hides it; a past expires_at hides it from users automatically.
CREATE TABLE IF NOT EXISTS banners (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  image_data  TEXT,
  text        TEXT NOT NULL DEFAULT '',
  link_url    TEXT NOT NULL DEFAULT '',
  button_text TEXT NOT NULL DEFAULT '',
  expires_at  TIMESTAMPTZ,
  sort_order  INT NOT NULL DEFAULT 0,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_banners_active_expiry ON banners(is_active, expires_at);

-- ------------------------------------------------- Social task categories + task images (v1.1.6)
-- The admin can now publish tasks under social categories (Facebook,
-- YouTube, Instagram, WhatsApp, Gmail) and attach one image per task.
-- The category CHECK on an existing table is not changed by the CREATE
-- TABLE above, so it is replaced explicitly here (idempotent).
ALTER TABLE tasks ADD COLUMN IF NOT EXISTS image_data TEXT;
ALTER TABLE tasks DROP CONSTRAINT IF EXISTS tasks_category_check;
ALTER TABLE tasks ADD CONSTRAINT tasks_category_check CHECK (category IN (
  'data_entry','survey','video','app_install','image_tagging','other',
  'facebook','youtube','instagram','whatsapp','gmail'));

-- ------------------------------------------------- Community feed + link cards (v1.1.9)
-- Feed: users post work opinions/experiences (text and/or one base64 JPEG
-- image, same DB-storage approach as banners). Soft deletes keep rows for
-- moderation history; the APIs only ever serve is_deleted = false.
-- users.can_post = false is the admin's posting ban (posts AND comments).
ALTER TABLE users ADD COLUMN IF NOT EXISTS can_post BOOLEAN NOT NULL DEFAULT true;

CREATE TABLE IF NOT EXISTS feed_posts (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  text        TEXT NOT NULL DEFAULT '',
  image_data  TEXT,
  is_deleted  BOOLEAN NOT NULL DEFAULT false,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_feed_posts_created ON feed_posts(created_at DESC) WHERE is_deleted = false;
CREATE INDEX IF NOT EXISTS idx_feed_posts_user_created ON feed_posts(user_id, created_at DESC);

CREATE TABLE IF NOT EXISTS feed_likes (
  post_id    UUID NOT NULL REFERENCES feed_posts(id) ON DELETE CASCADE,
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (post_id, user_id)
);

CREATE TABLE IF NOT EXISTS feed_comments (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  post_id     UUID NOT NULL REFERENCES feed_posts(id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  text        TEXT NOT NULL,
  is_deleted  BOOLEAN NOT NULL DEFAULT false,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_feed_comments_post ON feed_comments(post_id, created_at) WHERE is_deleted = false;

-- Dashboard link cards: admin adds a title + optional image + link; the
-- card shows on Home with a Start button that opens the link externally.
-- is_active = the admin's on/off switch (no app update needed either way).
CREATE TABLE IF NOT EXISTS link_cards (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title       TEXT NOT NULL,
  image_data  TEXT,
  url         TEXT NOT NULL,
  is_active   BOOLEAN NOT NULL DEFAULT true,
  sort_order  INT NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_link_cards_active ON link_cards(is_active, sort_order, created_at);

-- Feed stories: Facebook-style 24-hour photo/text stories at the top of
-- the Feed. Expired rows simply stop being served (expires_at check).
CREATE TABLE IF NOT EXISTS feed_stories (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  image_data TEXT,
  text       TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_feed_stories_active ON feed_stories(expires_at, created_at);

-- Support message deletion (soft): thread shows a "deleted" placeholder.
ALTER TABLE support_messages ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT false;


-- ------------------------------------------------- FCM push device tokens (v1.2.0)
-- One row per app installation. token is unique; when the same phone logs
-- in as a different user the API reassigns the row, and FCM UNREGISTERED
-- responses delete stale rows server-side (src/services/push.js).
CREATE TABLE IF NOT EXISTS device_tokens (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token      TEXT NOT NULL UNIQUE,
  platform   TEXT NOT NULL DEFAULT 'android',
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_device_tokens_user ON device_tokens(user_id);

-- ------------------------------------------------- Live features (LiveKit)
-- Live support (user screen-share + voice), admin screen-share demo,
-- group audio/video call and 1:1 calls (any user <-> any user, admin
-- included) run on LiveKit
-- (src/services/livekit.js, routes/live.js). These tables only track
-- session state; media never touches this server. room_name is
-- unguessable (<kind>-<uuid>) and the join token is minted per request,
-- so knowing a row id alone never grants room access.
-- Stale rows are expired lazily by the API (ringing call > 60s = missed,
-- support session > 4h / event > 6h = ended); the partial unique indexes
-- below make the one-open-session invariants hold even under races.

-- One user's live-support request: 'waiting' until an admin joins
-- ('active'), then 'ended' by either side.
CREATE TABLE IF NOT EXISTS live_sessions (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  room_name  TEXT NOT NULL UNIQUE,
  status     TEXT NOT NULL DEFAULT 'waiting' CHECK (status IN ('waiting','active','ended')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  started_at TIMESTAMPTZ,
  ended_at   TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_live_sessions_status_created ON live_sessions(status, created_at);
CREATE INDEX IF NOT EXISTS idx_live_sessions_user_created ON live_sessions(user_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_live_sessions_one_open_per_user
  ON live_sessions(user_id) WHERE status IN ('waiting','active');

-- Admin-broadcast rooms: 'demo' (admin screen-share, users watch) and
-- 'group' (group call, users listen until the admin lets them speak).
-- At most one active event per type.
CREATE TABLE IF NOT EXISTS live_events (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  type       TEXT NOT NULL CHECK (type IN ('demo','group')),
  room_name  TEXT NOT NULL UNIQUE,
  status     TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','ended')),
  started_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  ended_at   TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_live_events_type_status ON live_events(type, status, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_live_events_one_active_per_type
  ON live_events(type) WHERE status = 'active';

-- 1:1 calls: any authenticated user may call any other user (the admin
-- calling a user is just the caller_id = admin case). Blocked pairs
-- (user_blocks below) cannot call each other — enforced in routes/live.js.
CREATE TABLE IF NOT EXISTS live_calls (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  caller_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  callee_id   UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  room_name   TEXT NOT NULL UNIQUE,
  status      TEXT NOT NULL DEFAULT 'ringing'
              CHECK (status IN ('ringing','active','declined','ended','missed')),
  video       BOOLEAN NOT NULL DEFAULT false,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  answered_at TIMESTAMPTZ,
  ended_at    TIMESTAMPTZ,
  CHECK (caller_id <> callee_id)
);
-- v1.3.0 rename safety: if an earlier draft of this schema already created
-- live_calls with admin_id/user_id, rename in place (no-op otherwise).
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_name = 'live_calls' AND column_name = 'admin_id') THEN
    ALTER TABLE live_calls RENAME COLUMN admin_id TO caller_id;
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.columns
              WHERE table_name = 'live_calls' AND column_name = 'user_id') THEN
    ALTER TABLE live_calls RENAME COLUMN user_id TO callee_id;
  END IF;
END $$;
CREATE INDEX IF NOT EXISTS idx_live_calls_callee_status ON live_calls(callee_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_live_calls_caller_created ON live_calls(caller_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS idx_live_calls_one_ringing_per_callee
  ON live_calls(callee_id) WHERE status = 'ringing';
-- Drop the pre-rename index names if the rename path above was taken
-- (they would duplicate the indexes just created).
DROP INDEX IF EXISTS idx_live_calls_user_status;
DROP INDEX IF EXISTS idx_live_calls_admin_created;
DROP INDEX IF EXISTS idx_live_calls_one_ringing_per_user;

-- Push switches for live demo / group call announcements (Admin Panel
-- on/off, same pattern as feed_push_enabled). Admin-only settings:
-- never served by public GET /api/settings.
INSERT INTO app_settings (key, value) VALUES
  ('demo_push_enabled', 'true'::jsonb),            -- push all users when the admin starts a live demo
  ('group_push_enabled', 'true'::jsonb)            -- push all users when the admin starts a group call
ON CONFLICT (key) DO NOTHING;

-- --------------------------------------- Direct messages + blocking (v1.3.0)
-- User-to-user 1:1 chat (src/routes/dm.js). One conversation row per pair,
-- stored canonically with user_a < user_b so the UNIQUE pair can never
-- duplicate in reverse order. Photos are base64 JPEG text like support
-- chat (validated in the route via src/image.js, <=800 KB decoded).
-- Deleted messages are soft-deleted (is_deleted) and masked in API views,
-- same pattern as support_messages. Blocking (user_blocks) stops new
-- conversations, new messages and 1:1 calls in BOTH directions; existing
-- history stays readable. Safe user views in the API expose only
-- id/name/user_no/avatar — never gmail or whatsapp_number.
CREATE TABLE IF NOT EXISTS direct_conversations (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_a          UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  user_b          UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_message_at TIMESTAMPTZ,
  UNIQUE (user_a, user_b),
  CHECK (user_a < user_b)
);
CREATE INDEX IF NOT EXISTS idx_direct_conversations_user_a
  ON direct_conversations(user_a, last_message_at DESC NULLS LAST);
CREATE INDEX IF NOT EXISTS idx_direct_conversations_user_b
  ON direct_conversations(user_b, last_message_at DESC NULLS LAST);

CREATE TABLE IF NOT EXISTS direct_messages (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id UUID NOT NULL REFERENCES direct_conversations(id) ON DELETE CASCADE,
  sender_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  text            TEXT NOT NULL DEFAULT '',
  image_data      TEXT,
  is_deleted      BOOLEAN NOT NULL DEFAULT false,
  read_at         TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_direct_messages_conversation_created
  ON direct_messages(conversation_id, created_at DESC, id DESC);
-- Unread badge counts: messages from the other side not yet read.
CREATE INDEX IF NOT EXISTS idx_direct_messages_unread
  ON direct_messages(conversation_id, sender_id) WHERE read_at IS NULL;

CREATE TABLE IF NOT EXISTS user_blocks (
  blocker_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked ON user_blocks(blocked_id);

-- --------------------------------------- Public profiles (v1.3.0)
-- Facebook-like public profile fields (src/routes/users.js): short bio,
-- longer about text, and a cover photo (base64 JPEG text like avatar_data,
-- validated in the route via src/image.js, <=800 KB decoded). All nullable:
-- NULL = not set / cleared. Idempotent — safe on every setup run.
ALTER TABLE user_profiles ADD COLUMN IF NOT EXISTS bio TEXT;
ALTER TABLE user_profiles ADD COLUMN IF NOT EXISTS about TEXT;
ALTER TABLE user_profiles ADD COLUMN IF NOT EXISTS cover_data TEXT;

-- --------------------------------------- Payment Profiles (v1.3.3)
-- Two profiles (bKash + Nagad), each Phone + user-chosen Match Pin, set
-- in the Withdraw screen. Returned only to the owner and admin payloads;
-- never in public profile/DM/feed views. Withdrawal rows snapshot the
-- profile matching the chosen method.
ALTER TABLE users ADD COLUMN IF NOT EXISTS bkash_phone TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS bkash_profile_name TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS bkash_match_pin TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS nagad_phone TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS nagad_profile_name TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS nagad_match_pin TEXT;
ALTER TABLE withdrawals ADD COLUMN IF NOT EXISTS payment_phone TEXT;
ALTER TABLE withdrawals ADD COLUMN IF NOT EXISTS payment_profile_name TEXT;
ALTER TABLE withdrawals ADD COLUMN IF NOT EXISTS payment_match_pin TEXT;

ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen_at TIMESTAMPTZ;

-- --------------------------------------- Friends (v1.3.6)
-- One directional row per request (src/routes/dm.js friends API):
-- 'pending' until the addressee accepts/rejects; an 'accepted' row IS
-- the friendship (either direction), unfriending deletes the row, and
-- a rejected row is revived to 'pending' if the pair retries, so the
-- API keeps at most one row per unordered pair. The UNIQUE pair +
-- CHECK below enforce direction uniqueness and no self-requests at the
-- DB level; both FKs cascade so deleting a user removes their requests
-- and friendships. Idempotent — safe on every setup run.
CREATE TABLE IF NOT EXISTS friend_requests (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  addressee_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status       TEXT NOT NULL DEFAULT 'pending'
               CHECK (status IN ('pending','accepted','rejected')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  responded_at TIMESTAMPTZ,
  UNIQUE (requester_id, addressee_id),
  CHECK (requester_id <> addressee_id)
);
CREATE INDEX IF NOT EXISTS idx_friend_requests_addressee_status
  ON friend_requests(addressee_id, status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_friend_requests_requester_status
  ON friend_requests(requester_id, status, created_at DESC);

-- Ad section switches + daily ad limit (v1.3.6): per-slot on/off for the
-- eight banner slots (default on) and a per-user daily ad cap
-- (0 = unlimited), admin-editable; served as ads.sections / ads.dailyLimit
-- by GET /api/settings. Seeded here so Admin GET /settings shows them;
-- ON CONFLICT DO NOTHING keeps the admin's choices on re-runs.
INSERT INTO app_settings (key, value) VALUES
  ('ad_section_home_enabled', 'true'::jsonb),
  ('ad_section_home2_enabled', 'true'::jsonb),
  ('ad_section_tasks_enabled', 'true'::jsonb),
  ('ad_section_task_details_enabled', 'true'::jsonb),
  ('ad_section_wallet_enabled', 'true'::jsonb),
  ('ad_section_withdraw_enabled', 'true'::jsonb),
  ('ad_section_profile_enabled', 'true'::jsonb),
  ('ad_section_feed_enabled', 'true'::jsonb),
  ('ad_daily_limit', '0'::jsonb)                   -- max ads per user per day (0 = unlimited)
ON CONFLICT (key) DO NOTHING;

-- Seed tasks (v1.3.6): YouTube subscribe + Telegram join, published,
-- reward admin-editable, proof screenshot/link, pay only on Admin
-- approve. Inserted only when a task with that title does not exist.
INSERT INTO tasks (title, description, category, google_sheets_url,
  instructions, submission_instructions, reward_paisa, estimated_minutes, status)
SELECT 'YouTube চ্যানেল সাবস্ক্রাইব করুন',
  'আমাদের YouTube চ্যানেল সাবস্ক্রাইব করে প্রমাণ জমা দিন।',
  'youtube', '',
  'Admin Panel থেকে এই টাস্কে চ্যানেলের লিংক বসানো হবে। লিংকে গিয়ে চ্যানেলটি Subscribe করুন, তারপর সাবস্ক্রাইব করা অবস্থার স্ক্রিনশট তুলুন।',
  'স্ক্রিনশট প্রমাণ হিসেবে যোগ করে Submit করুন (অথবা প্রমাণের লিংক লিখুন)। Admin যাচাই করে Approve করলেই Reward Wallet-এ যোগ হবে।',
  200, 2, 'published'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE title='YouTube চ্যানেল সাবস্ক্রাইব করুন');

INSERT INTO tasks (title, description, category, google_sheets_url,
  instructions, submission_instructions, reward_paisa, estimated_minutes, status)
SELECT 'Telegram চ্যানেলে জয়েন করুন',
  'আমাদের Telegram চ্যানেলে জয়েন করে প্রমাণ জমা দিন।',
  'other', 'https://t.me/dataentrywork640',
  'Start Task চাপলে Telegram চ্যানেল খুলবে। Join বাটনে চাপ দিয়ে চ্যানেলে যোগ দিন, তারপর জয়েন করা অবস্থার স্ক্রিনশট তুলুন।',
  'স্ক্রিনশট প্রমাণ হিসেবে যোগ করে Submit করুন (অথবা প্রমাণের লিংক লিখুন)। Admin যাচাই করে Approve করলেই Reward Wallet-এ যোগ হবে।',
  200, 2, 'published'
WHERE NOT EXISTS (SELECT 1 FROM tasks WHERE title='Telegram চ্যানেলে জয়েন করুন');
